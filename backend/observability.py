import logging
import os
import time
import uuid
from contextlib import contextmanager
from typing import Any, Dict, Generator, Optional

logger = logging.getLogger("digidoc.observability")
if not logger.handlers:
    handler = logging.StreamHandler()
    handler.setFormatter(logging.Formatter("[%(asctime)s] %(levelname)s %(name)s: %(message)s"))
    logger.addHandler(handler)
    logger.setLevel(logging.INFO)

try:
    from langfuse import Langfuse  # type: ignore
    _HAS_LANGFUSE = True
except ImportError:
    Langfuse = None  # type: ignore
    _HAS_LANGFUSE = False


_langfuse_client = None


def get_langfuse_client():
    """Return a configured Langfuse client if credentials are set, else None."""
    global _langfuse_client
    if _langfuse_client is not None:
        return _langfuse_client
    pub = os.getenv("LANGFUSE_PUBLIC_KEY")
    sec = os.getenv("LANGFUSE_SECRET_KEY")
    host = os.getenv("LANGFUSE_HOST", "https://cloud.langfuse.com")
    if _HAS_LANGFUSE and Langfuse is not None and pub and sec:
        try:
            _langfuse_client = Langfuse(public_key=pub, secret_key=sec, host=host)
            return _langfuse_client
        except Exception as exc:
            logger.warning("Failed to initialize Langfuse client: %s", exc)
    return None


class TraceSpan:
    """Lightweight trace span backed by Langfuse when configured and structured logs always."""

    def __init__(self, name: str, user_id: Optional[str] = None, metadata: Optional[Dict[str, Any]] = None):
        self.trace_id = uuid.uuid4().hex[:16]
        self.name = name
        self.user_id = user_id
        self.metadata = metadata or {}
        self.events = []
        self.start_time = time.perf_counter()
        self._lf_trace = None

        client = get_langfuse_client()
        if client is not None:
            try:
                self._lf_trace = client.trace(
                    id=self.trace_id,
                    name=name,
                    user_id=user_id,
                    metadata=self.metadata,
                )
            except Exception:
                self._lf_trace = None

    def span(self, step_name: str, input_data: Optional[Dict[str, Any]] = None, output_data: Optional[Dict[str, Any]] = None) -> None:
        elapsed_ms = round((time.perf_counter() - self.start_time) * 1000, 2)
        self.events.append({"step": step_name, "elapsed_ms": elapsed_ms})
        if self._lf_trace is not None:
            try:
                self._lf_trace.span(name=step_name, input=input_data, output=output_data)
            except Exception:
                pass

    def finish(self, status: str = "ok", summary: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        total_ms = round((time.perf_counter() - self.start_time) * 1000, 2)
        payload = {
            "trace_id": self.trace_id,
            "workflow": self.name,
            "status": status,
            "duration_ms": total_ms,
            "steps": self.events,
            "langfuse_enabled": self._lf_trace is not None,
        }
        if summary:
            payload["summary"] = summary
        logger.info("trace=%s workflow=%s status=%s duration_ms=%.2f", self.trace_id, self.name, status, total_ms)
        return payload


@contextmanager
def trace_workflow(
    name: str,
    user_id: Optional[str] = None,
    metadata: Optional[Dict[str, Any]] = None,
) -> Generator[TraceSpan, None, None]:
    tracer = TraceSpan(name=name, user_id=user_id, metadata=metadata)
    try:
        yield tracer
        tracer.finish(status="ok")
    except Exception as exc:
        tracer.finish(status="error", summary={"error": str(exc)})
        raise
