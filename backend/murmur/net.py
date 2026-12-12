"""One shared HTTP client for every call to Groq and OpenRouter.

Opening a new HTTPS connection costs a TLS handshake, measured at roughly
100ms+ per call on 2026-12-12, and each dictation makes two calls
(transcribe, then polish). A shared client keeps the connection open between
calls, and warm() opens it while the user is still speaking, so the
handshake happens behind their speech instead of after it.
"""
import httpx

# httpx closes idle connections after 5s by default. A dictation is often
# longer than that, which would throw away the connection warm() opened.
# The server may still close it earlier; post() recovers from that.
_LIMITS = httpx.Limits(max_keepalive_connections=4, keepalive_expiry=120.0)
_client: httpx.AsyncClient | None = None


def client() -> httpx.AsyncClient:
    global _client
    if _client is None or _client.is_closed:
        _client = httpx.AsyncClient(limits=_LIMITS, timeout=30.0)
    return _client


async def post(url: str, **kwargs) -> httpx.Response:
    """POST through the shared client. A connection the server closed while
    idle fails on reuse with a protocol error; retry once on a fresh one."""
    try:
        return await client().post(url, **kwargs)
    except (httpx.RemoteProtocolError, httpx.ReadError) as e:
        print(f"[murmur] stale connection ({type(e).__name__}), retrying once")
        return await client().post(url, **kwargs)


async def warm(url: str) -> None:
    """Open a connection to url's host ahead of time. Unauthenticated HEAD, so
    it touches no rate limit. Best effort: never raises."""
    try:
        await client().head(url, timeout=3.0)
    except Exception:
        pass
