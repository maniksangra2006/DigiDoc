import base64
import hashlib
import hmac
import json
import os
import re
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, Optional

import jwt

try:
    from cryptography.fernet import Fernet
    _HAS_FERNET = True
except ImportError:
    Fernet = None  # type: ignore
    _HAS_FERNET = False


JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "digidoc-dev-secret-change-in-production-2026")
JWT_ALGORITHM = "HS256"
JWT_EXPIRE_HOURS = int(os.getenv("JWT_EXPIRE_HOURS", "72"))

ENCRYPTION_SECRET = os.getenv("ENCRYPTION_KEY", "digidoc-at-rest-encryption-secret-2026")
STORAGE_DIR = Path(os.getenv("REPORT_STORAGE_DIR", Path(__file__).resolve().parent / "storage" / "reports"))
STORAGE_DIR.mkdir(parents=True, exist_ok=True)


def hash_password(password: str) -> str:
    """Hash a password using PBKDF2-HMAC-SHA256 with a random 16-byte salt."""
    if not password or len(password) < 6:
        raise ValueError("Password must be at least 6 characters long.")
    salt = os.urandom(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 210_000)
    return f"pbkdf2_sha256$210000${base64.b64encode(salt).decode()}${base64.b64encode(digest).decode()}"


def verify_password(password: str, stored_hash: Optional[str]) -> bool:
    """Verify a plaintext password against a stored PBKDF2-HMAC-SHA256 hash."""
    if not stored_hash or not password:
        return False
    try:
        scheme, iter_str, salt_b64, digest_b64 = stored_hash.split("$", 3)
        if scheme != "pbkdf2_sha256":
            return False
        iterations = int(iter_str)
        salt = base64.b64decode(salt_b64)
        expected = base64.b64decode(digest_b64)
        candidate = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations)
        return hmac.compare_digest(candidate, expected)
    except Exception:
        return False


def create_access_token(
    user_id: str,
    email: str,
    role: str,
    name: str,
    specialty: Optional[str] = None,
    expires_hours: int = JWT_EXPIRE_HOURS,
) -> str:
    """Create a signed HS256 JWT access token for simple email authentication."""
    now = datetime.now(timezone.utc)
    payload: Dict[str, Any] = {
        "sub": user_id,
        "user_id": user_id,
        "email": email,
        "role": role,
        "name": name,
        "specialty": specialty,
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(hours=expires_hours)).timestamp()),
        "iss": "digidoc-api",
    }
    return jwt.encode(payload, JWT_SECRET_KEY, algorithm=JWT_ALGORITHM)


def decode_access_token(token: str) -> Dict[str, Any]:
    """Verify and decode a DigiDoc HS256 JWT token."""
    return jwt.decode(
        token,
        JWT_SECRET_KEY,
        algorithms=[JWT_ALGORITHM],
        issuer="digidoc-api",
    )


def _derive_fernet_key() -> bytes:
    raw = hashlib.sha256(ENCRYPTION_SECRET.encode("utf-8")).digest()
    return base64.urlsafe_b64encode(raw)


def _xor_keystream(data: bytes, key: bytes, nonce: bytes) -> bytes:
    out = bytearray(len(data))
    counter = 0
    offset = 0
    while offset < len(data):
        block = hashlib.sha256(key + nonce + counter.to_bytes(8, "big")).digest()
        take = min(len(block), len(data) - offset)
        for i in range(take):
            out[offset + i] = data[offset + i] ^ block[i]
        offset += take
        counter += 1
    return bytes(out)


def encrypt_bytes(plaintext: bytes) -> bytes:
    """Encrypt binary data at rest using Fernet (AES-128-CBC + HMAC) or HMAC-SHA256 fallback."""
    if _HAS_FERNET and Fernet is not None:
        return b"FRN1:" + Fernet(_derive_fernet_key()).encrypt(plaintext)
    key = hashlib.sha256(ENCRYPTION_SECRET.encode("utf-8")).digest()
    nonce = os.urandom(16)
    ciphertext = _xor_keystream(plaintext, key, nonce)
    tag = hmac.new(key, nonce + ciphertext, hashlib.sha256).digest()
    return b"LOC1:" + base64.urlsafe_b64encode(nonce + tag + ciphertext)


def decrypt_bytes(blob: bytes) -> bytes:
    """Decrypt binary data encrypted with encrypt_bytes."""
    if blob.startswith(b"FRN1:"):
        if not (_HAS_FERNET and Fernet is not None):
            raise RuntimeError("cryptography package required to decrypt Fernet payload")
        return Fernet(_derive_fernet_key()).decrypt(blob[5:])
    if blob.startswith(b"LOC1:"):
        raw = base64.urlsafe_b64decode(blob[5:])
        nonce, tag, ciphertext = raw[:16], raw[16:48], raw[48:]
        key = hashlib.sha256(ENCRYPTION_SECRET.encode("utf-8")).digest()
        expected = hmac.new(key, nonce + ciphertext, hashlib.sha256).digest()
        if not hmac.compare_digest(tag, expected):
            raise ValueError("Encrypted payload failed integrity verification")
        return _xor_keystream(ciphertext, key, nonce)
    # Unencrypted legacy fallback
    return blob


def encrypt_text(text: str) -> str:
    """Encrypt sensitive text (e.g., extracted medical report text) for DB storage."""
    if not text:
        return ""
    return encrypt_bytes(text.encode("utf-8")).decode("ascii")


def decrypt_text(token: Optional[str]) -> str:
    """Decrypt text encrypted with encrypt_text."""
    if not token:
        return ""
    return decrypt_bytes(token.encode("ascii")).decode("utf-8")


def sanitize_filename(filename: str) -> str:
    """Sanitize uploaded filenames to prevent path traversal."""
    base = os.path.basename(filename or "report")
    cleaned = re.sub(r"[^A-Za-z0-9._-]", "_", base)
    return cleaned[:100] or "report"


def save_encrypted_report_file(user_id: str, filename: str, raw_bytes: bytes) -> Dict[str, str]:
    """Encrypt and store a medical report file on disk, returning path and SHA-256 digest."""
    safe_user = re.sub(r"[^A-Za-z0-9_-]", "_", user_id)
    user_dir = STORAGE_DIR / safe_user
    user_dir.mkdir(parents=True, exist_ok=True)
    safe_name = sanitize_filename(filename)
    stored_name = f"{uuid.uuid4().hex}_{safe_name}.enc"
    target_path = user_dir / stored_name
    encrypted = encrypt_bytes(raw_bytes)
    target_path.write_bytes(encrypted)
    sha256_hex = hashlib.sha256(raw_bytes).hexdigest()
    return {
        "storage_path": str(target_path),
        "sha256": sha256_hex,
        "safe_filename": safe_name,
    }


def load_encrypted_report_file(storage_path: str) -> bytes:
    """Read and decrypt a stored medical report file."""
    path = Path(storage_path)
    if not path.exists():
        raise FileNotFoundError("Stored medical report file not found.")
    return decrypt_bytes(path.read_bytes())


def record_audit_log(
    db: Any,
    user_id: Optional[str],
    actor_role: str,
    action: str,
    resource_type: str,
    resource_id: Optional[str] = None,
    status: str = "success",
    details: Optional[Dict[str, Any]] = None,
) -> None:
    """Persist an immutable audit trail entry without leaking raw secrets."""
    try:
        import models

        entry = models.AuditLog(
            user_id=user_id,
            actor_role=actor_role,
            action=action,
            resource_type=resource_type,
            resource_id=str(resource_id) if resource_id is not None else None,
            status=status,
            details_json=json.loads(json.dumps(details or {}, default=str)),
        )
        db.add(entry)
        db.commit()
    except Exception:
        db.rollback()
