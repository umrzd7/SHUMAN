"""Пайвастшавӣ ба сервер (Supabase): танзимот, маҳсулот, фармоишҳо, админ.

Дар Android / Windows — urllib, дар веб (браузер) — XMLHttpRequest.
Агар сервер танзим нашуда бошад, барнома бо маълумоти дохилӣ кор мекунад.
"""
import json
import sys
import time
import urllib.parse

from . import config

IS_WEB = sys.platform == "emscripten"


class ApiError(Exception):
    def __init__(self, status, message, code=""):
        super().__init__(f"{status}: {message}")
        self.status = status
        self.message = message
        self.code = code or ""


_SSL = None


def _ssl_context():
    """Як контексти SSL барои ҳамаи дархостҳо (сохтани он ҳар бор суст аст)."""
    global _SSL
    if _SSL is None:
        import ssl

        try:
            import certifi

            _SSL = ssl.create_default_context(cafile=certifi.where())
        except Exception:
            _SSL = ssl.create_default_context()
    return _SSL


# Дархостҳое, ки такрор кардани онҳо бехатар аст (хондан ё фармоиш бо калиди ягона).
_SAFE_RPC = ("/rpc/create_order", "/rpc/orders_by_tokens", "/rpc/check_promo", "/rpc/is_admin", "/rpc/my_role")
_RETRY_STATUS = (0, 429, 502, 503, 504)


def http(method, url, headers=None, body=None, timeout=15, raw=None):
    """Дархост бо такрори худкор, вақте ки сервер банд аст ё шабака лаҳзае канда шуд."""
    retry = raw is None and (method == "GET" or any(url.split("?")[0].endswith(r) for r in _SAFE_RPC))
    delays = (0.5, 1.2) if retry else ()
    for attempt in range(len(delays) + 1):
        try:
            return _http_once(method, url, headers, body, timeout, raw)
        except ApiError as e:
            if attempt >= len(delays) or e.status not in _RETRY_STATUS:
                raise
            time.sleep(delays[attempt])


def _http_once(method, url, headers=None, body=None, timeout=15, raw=None):
    headers = dict(headers or {})
    data = None
    if raw is not None:
        data = raw
    elif body is not None:
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
        headers.setdefault("Content-Type", "application/json")

    if IS_WEB:
        from js import XMLHttpRequest  # type: ignore

        xhr = XMLHttpRequest.new()
        xhr.open(method, url, False)
        for k, v in headers.items():
            xhr.setRequestHeader(k, v)
        if raw is not None:
            from js import Uint8Array  # type: ignore
            from pyodide.ffi import to_js  # type: ignore

            xhr.send(Uint8Array.new(to_js(raw)))
        elif data is not None:
            xhr.send(data.decode("utf-8"))
        else:
            xhr.send()
        status, text = int(xhr.status), str(xhr.responseText or "")
        if status == 0:
            raise ApiError(0, "Пайваст нашуд (интернетро санҷед)")
    else:
        import urllib.error
        import urllib.request

        req = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=timeout, context=_ssl_context()) as r:
                status, text = r.status, r.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as e:
            status, text = e.code, e.read().decode("utf-8", "replace")
        except Exception as e:  # шабака нест, DNS, timeout
            raise ApiError(0, f"Пайваст нашуд: {e}")

    try:
        payload = json.loads(text) if text.strip() else None
    except ValueError:
        payload = text
    if status >= 400:
        msg, code = payload, ""
        if isinstance(payload, dict):
            msg = (payload.get("msg") or payload.get("message") or payload.get("error_description")
                   or payload.get("error") or payload)
            code = str(payload.get("error_code") or payload.get("code") or "")
        raise ApiError(status, str(msg), code)
    return payload


def configured():
    url = (config.SUPABASE_URL or "").strip()
    key = (config.SUPABASE_ANON_KEY or "").strip()
    return url.startswith("https://") and len(key) > 20


def _base():
    return config.SUPABASE_URL.strip().rstrip("/")


def _headers(token=None, prefer=None):
    key = config.SUPABASE_ANON_KEY.strip()
    h = {"apikey": key}
    # Калиди кӯҳна (anon, JWT "eyJ...") дар Authorization ҳам меравад;
    # калиди нав (sb_publishable_...) — танҳо дар apikey.
    if token:
        h["Authorization"] = f"Bearer {token}"
    elif key.startswith("eyJ"):
        h["Authorization"] = f"Bearer {key}"
    if prefer:
        h["Prefer"] = prefer
    return h


# --- REST -------------------------------------------------------------------

def select(table, query="select=*", token=None):
    return http("GET", f"{_base()}/rest/v1/{table}?{query}", _headers(token)) or []


def insert(table, rows, token=None, upsert=False, returning=False):
    prefer = ["return=representation" if returning else "return=minimal"]
    if upsert:
        prefer.append("resolution=merge-duplicates")
    return http("POST", f"{_base()}/rest/v1/{table}", _headers(token, ",".join(prefer)), rows)


def update(table, match, values, token=None):
    q = "&".join(f"{k}=eq.{urllib.parse.quote(str(v))}" for k, v in match.items())
    return http("PATCH", f"{_base()}/rest/v1/{table}?{q}", _headers(token, "return=minimal"), values)


def delete(table, match, token=None):
    q = "&".join(f"{k}=eq.{urllib.parse.quote(str(v))}" for k, v in match.items())
    return http("DELETE", f"{_base()}/rest/v1/{table}?{q}", _headers(token, "return=minimal"))


def rpc(fn, args, token=None):
    return http("POST", f"{_base()}/rest/v1/rpc/{fn}", _headers(token), args)


# --- Auth (админ) ---------------------------------------------------------

def sign_in(email, password):
    data = http("POST", f"{_base()}/auth/v1/token?grant_type=password",
                {"apikey": config.SUPABASE_ANON_KEY.strip()}, {"email": email, "password": password})
    return _session(data)


def refresh(refresh_token):
    data = http("POST", f"{_base()}/auth/v1/token?grant_type=refresh_token",
                {"apikey": config.SUPABASE_ANON_KEY.strip()}, {"refresh_token": refresh_token})
    return _session(data)


def _key_header():
    return {"apikey": config.SUPABASE_ANON_KEY.strip()}


def _redirect(mode):
    base = (config.AUTH_CALLBACK_URL or "").strip()
    return base + ("&" if "?" in base else "?") + "mode=" + mode + "&lang=" + (config.LANG or "tg") if base else ""


def sign_up(email, password, name=""):
    """Бақайдгирӣ. Сессия бармегардонад ё None (агар тасдиқи почта лозим бошад).
    Агар почта аллакай сабт шуда бошад, ApiError(code="user_already_exists") мебарорад."""
    q = "?redirect_to=" + urllib.parse.quote(_redirect("confirm"), safe="") if _redirect("confirm") else ""
    data = http("POST", f"{_base()}/auth/v1/signup{q}", _key_header(),
                {"email": email, "password": password, "data": {"name": name, "full_name": name}})
    if isinstance(data, dict) and data.get("access_token"):
        return _session(data)
    user = data.get("user", data) if isinstance(data, dict) else {}
    # Supabase барои почтаи аллакай сабтшуда корбари «холӣ» (identities = []) бармегардонад.
    if isinstance(user, dict) and user.get("identities") == []:
        raise ApiError(422, "User already registered", "user_already_exists")
    return None


def resend_confirmation(email):
    q = "?redirect_to=" + urllib.parse.quote(_redirect("confirm"), safe="") if _redirect("confirm") else ""
    http("POST", f"{_base()}/auth/v1/resend{q}", _key_header(), {"type": "signup", "email": email})


def recover(email):
    q = "?redirect_to=" + urllib.parse.quote(_redirect("recovery"), safe="") if _redirect("recovery") else ""
    http("POST", f"{_base()}/auth/v1/recover{q}", _key_header(), {"email": email})


def get_user(token):
    return http("GET", f"{_base()}/auth/v1/user", _headers(token))


def update_user(values, token=None):
    return http("PUT", f"{_base()}/auth/v1/user", _headers(token), values)


def sign_out(token, scope="local"):
    try:
        http("POST", f"{_base()}/auth/v1/logout?scope={scope}", _headers(token), {})
    except Exception:
        pass


def pkce_pair():
    import base64
    import hashlib
    import secrets

    verifier = secrets.token_urlsafe(48)[:64]
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    return verifier, challenge


def oauth_url(provider, redirect_to, challenge):
    q = urllib.parse.urlencode({"provider": provider, "redirect_to": redirect_to,
                                "code_challenge": challenge, "code_challenge_method": "s256"})
    return f"{_base()}/auth/v1/authorize?{q}"


def exchange_code(code, verifier):
    data = http("POST", f"{_base()}/auth/v1/token?grant_type=pkce", {"apikey": config.SUPABASE_ANON_KEY.strip()},
                {"auth_code": code, "code_verifier": verifier})
    return _session(data)


def _session(data):
    if not isinstance(data, dict) or "access_token" not in data:
        raise ApiError(401, "Ворид шудан нашуд")
    user = data.get("user") or {}
    meta = user.get("user_metadata") or {}
    return {
        "access_token": data["access_token"],
        "refresh_token": data.get("refresh_token", ""),
        "expires_at": time.time() + int(data.get("expires_in", 3600)) - 60,
        "email": user.get("email", ""),
        "user_id": user.get("id", ""),
        "name": meta.get("name") or meta.get("full_name") or "",
        "avatar": meta.get("avatar_url") or meta.get("picture") or "",
        "provider": (user.get("app_metadata") or {}).get("provider", "email"),
        "verified": bool(user.get("email_confirmed_at") or user.get("confirmed_at")),
    }


# --- Аксҳо: SAADI CLOUD ё Supabase Storage -----------------------------------

def saadi_configured():
    return (config.SAADI_URL or "").startswith("http") and bool(config.SAADI_PROJECT_ID) and bool(config.SAADI_BUCKET)


def sign_url(bucket, path, token, expires=3600):
    """Пайванди муваққатӣ барои файли пинҳон (масалан, акси чат)."""
    path = "/".join(seg for seg in str(path).split("/") if seg and seg != "..")
    r = http("POST", f"{_base()}/storage/v1/object/sign/{bucket}/{path}",
             {**_headers(token), "Content-Type": "application/json"}, {"expiresIn": int(expires)})
    url = (r or {}).get("signedURL") or (r or {}).get("signedUrl") or ""
    if not url:
        raise ApiError(500, "signed url")
    return url if url.startswith("http") else f"{_base()}/storage/v1{url}"


def upload_image(data, filename, content_type, token):
    """Аксро бор мекунад ва пайванди кушодаи онро бармегардонад."""
    safe = "".join(ch for ch in filename if ch.isascii() and (ch.isalnum() or ch in "._-")) or "photo.jpg"
    if saadi_configured():
        base = config.SAADI_URL.strip().rstrip("/")
        obj = http("POST", f"{base}/api/v1/projects/{config.SAADI_PROJECT_ID}/buckets/{config.SAADI_BUCKET}/objects",
                   {"Authorization": f"Bearer {token}", "X-File-Name": safe, "Content-Type": content_type},
                   raw=data, timeout=120)
        if not isinstance(obj, dict) or not obj.get("id"):
            raise ApiError(500, "SAADI CLOUD ҷавоби нодуруст дод")
        return f"{base}/api/v1/public/objects/{obj['id']}"
    path = f"{int(time.time() * 1000)}-{safe}"
    bucket = config.SUPABASE_BUCKET
    http("POST", f"{_base()}/storage/v1/object/{bucket}/{path}",
         {**_headers(token), "Content-Type": content_type, "x-upsert": "true"}, raw=data, timeout=120)
    return f"{_base()}/storage/v1/object/public/{bucket}/{path}"
