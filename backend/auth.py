import os
import jwt
from fastapi import Depends, Header, HTTPException, status
from sqlalchemy.orm import Session

from database import get_db
import models
from security import decode_access_token

ALLOW_DEV_TOKENS = os.getenv("ALLOW_DEV_TOKENS", "True").lower() in ("true", "1", "yes")


def verify_token(authorization: str = Header(...)) -> dict:
    """Verify a DigiDoc JWT Bearer token (or explicit dev token in test mode)."""
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authorization header format. Must be Bearer <token>",
        )

    token = authorization.split(" ", 1)[1].strip()
    if not token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing bearer token")

    # 1. Verify signed HS256 JWT token issued by /api/auth/register or /api/auth/login
    try:
        payload = decode_access_token(token)
        return {
            "uid": payload.get("user_id") or payload.get("sub"),
            "email": payload.get("email"),
            "name": payload.get("name"),
            "role": payload.get("role", "patient"),
            "specialty": payload.get("specialty"),
        }
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Session expired. Please sign in again.")
    except jwt.InvalidTokenError:
        pass

    # 2. Optional dev-mode token fallback for automated tests / offline dev
    if ALLOW_DEV_TOKENS and token.startswith("dev-token-"):
        parts = token.split("-")
        role = parts[2] if len(parts) > 2 else "patient"
        specialty = parts[3] if len(parts) > 3 else "General Medicine"
        uid = parts[4] if len(parts) > 4 else f"mock_{role}_uid"
        email = "-".join(parts[5:]) if len(parts) > 5 else f"{role}@example.com"
        return {
            "uid": uid,
            "email": email,
            "name": f"Mock {role.capitalize()}",
            "picture": None,
            "role": role,
            "specialty": specialty,
        }

    raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired authentication token.")


def get_current_user(token_data: dict = Depends(verify_token), db: Session = Depends(get_db)) -> models.User:
    uid = token_data.get("uid")
    user = db.query(models.User).filter(models.User.id == uid).first()
    if not user:
        user = models.User(
            id=uid,
            email=token_data.get("email") or f"{uid}@digidoc.local",
            name=token_data.get("name") or "DigiDoc User",
            role=token_data.get("role") or "patient",
            profile_pic=token_data.get("picture"),
        )
        db.add(user)
        db.commit()
        db.refresh(user)
    if not user.is_active:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Account is deactivated.")
    return user


def require_role(required_role: str):
    def _checker(current_user: models.User = Depends(get_current_user)) -> models.User:
        if current_user.role != required_role:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Access restricted to {required_role} accounts.",
            )
        return current_user
    return _checker


def require_consent(consent_type: str):
    def _checker(
        current_user: models.User = Depends(get_current_user),
        db: Session = Depends(get_db),
    ) -> models.User:
        consent = (
            db.query(models.UserConsent)
            .filter(
                models.UserConsent.user_id == current_user.id,
                models.UserConsent.consent_type == consent_type,
                models.UserConsent.granted.is_(True),
                models.UserConsent.revoked_at.is_(None),
            )
            .first()
        )
        if not consent:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Explicit user consent '{consent_type}' is required before processing this medical data.",
            )
        return current_user
    return _checker
