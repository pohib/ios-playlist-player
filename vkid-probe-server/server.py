#!/usr/bin/env python3
"""Local VK ID OAuth + public VK audio access probe. No persistent token storage."""
import base64
import hashlib
import html
import json
import os
import re
import secrets
import time
import urllib.error
import urllib.parse
import urllib.request
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST, PORT = "127.0.0.1", int(os.getenv("VKID_PROBE_PORT", "8765"))
API_VERSION = os.getenv("VK_API_VERSION", "5.199")
VKID_APP_ID = os.getenv("VKID_APP_ID", "54941138")
DEFAULT_PROFILE_ID = "241688629"
CALLBACK_PATH = "/vkid/callback"
SESSIONS = {}


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def api_call(method, params):
    # POST keeps access_token out of request URLs, browser history and proxy URL logs.
    payload = urllib.parse.urlencode({**params, "v": API_VERSION}).encode("utf-8")
    request = urllib.request.Request(
        "https://api.vk.com/method/" + method,
        data=payload,
        headers={"User-Agent": "VKIDAudioProbe/1.1",
                 "Content-Type": "application/x-www-form-urlencoded"},
        method="POST")
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        return json.loads(exc.read().decode("utf-8", errors="replace") or "{}")


def api_identity_check(access_token, user_info):
    # Baseline control: verify that this VK ID access token is accepted by
    # an ordinary VK API method before interpreting audio.get failures.
    user = user_info.get("user", {}) if isinstance(user_info, dict) else {}
    user_id = user.get("user_id") or user.get("id")
    params = {"access_token": access_token, "fields": "screen_name"}
    if user_id:
        params["user_ids"] = user_id
    response = api_call("users.get", params)
    if "response" in response and response["response"]:
        first = response["response"][0]
        return {"ok": True, "user": first}
    return {"ok": False, "error": response.get("error", response)}


def public_audio_page_check(owner_id):
    # Anonymous read-only check: no cookies, no Authorization header and no token.
    # This only determines whether VK exposes audio markup to an unauthenticated visitor.
    url = "https://vk.ru/audios" + str(owner_id)
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "Mozilla/5.0 (compatible; VKIDAudioProbe/1.2)"},
        method="GET")
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            final_url = response.geturl()
            body = response.read(2_000_000).decode("utf-8", errors="replace")
            markers = len(re.findall(r"data-audio\s*=", body))
            login_redirect = ("login.vk.ru" in final_url or
                              "/login" in urllib.parse.urlparse(final_url).path)
            return {"ok": not login_redirect and markers > 0,
                    "http_status": response.status,
                    "final_url": final_url,
                    "audio_markers": markers,
                    "login_redirect": login_redirect}
    except urllib.error.HTTPError as exc:
        return {"ok": False, "http_status": exc.code,
                "final_url": exc.geturl(), "audio_markers": 0,
                "error": "HTTP %s" % exc.code}
    except Exception as exc:
        return {"ok": False, "error": type(exc).__name__ + ": " + str(exc)}


def audio_check(access_token, owner_id=None):
    params = {"count": 30, "access_token": access_token}
    if owner_id is not None:
        params["owner_id"] = owner_id
    response = api_call("audio.get", params)
    if "response" in response:
        payload = response["response"]
        return {"ok": True, "count": len(payload.get("items", [])),
                "tracks": [{"artist": t.get("artist", ""), "title": t.get("title", "")}
                           for t in payload.get("items", [])[:30]]}
    return {"ok": False, "error": response.get("error", response)}


def page(title, body):
    source = """<!doctype html><html lang="ru"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>""" + html.escape(title) + """</title>
<style>
:root{color-scheme:dark}body{font:16px -apple-system,BlinkMacSystemFont,sans-serif;background:#0b1220;color:#eef4ff;margin:0;padding:24px}
main{max-width:680px;margin:6vh auto;background:#131e30;border:1px solid #263650;border-radius:20px;padding:24px}
h1{font-size:25px}p,small{color:#aab8cc;line-height:1.55}input,button{box-sizing:border-box;width:100%;padding:14px;border-radius:11px;margin:7px 0 14px;font:inherit}
input{background:#0b1423;border:1px solid #344761;color:white}button{background:#4b9fff;color:#061323;border:0;font-weight:700}
code,pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#0a1321;padding:12px;border-radius:10px}.ok{color:#65dfad}.bad{color:#ff9e9e}li{margin:8px 0}
</style><main><h1>""" + html.escape(title) + "</h1>" + body + "</main></html>"
    return source.encode("utf-8")


class Handler(BaseHTTPRequestHandler):
    server_version = "VKIDAudioProbe/1.0"

    def log_message(self, fmt, *args):
        # Callback query strings contain one-time codes; never log them.
        print("[%s] %s %s" % (self.log_date_time_string(), self.command, self.path.split("?")[0]))

    def session(self):
        cookie = SimpleCookie(self.headers.get("Cookie", ""))
        morsel = cookie.get("vkid_probe")
        sid = morsel.value if morsel else ""
        if sid not in SESSIONS:
            sid = secrets.token_urlsafe(24)
            SESSIONS[sid] = {"created": time.time()}
        return sid, SESSIONS[sid]

    def external_base(self):
        host = self.headers.get("Host", "")
        proto = self.headers.get("X-Forwarded-Proto", "https")
        if not re.fullmatch(r"[A-Za-z0-9.-]+(?::[0-9]{1,5})?", host):
            raise ValueError("Недопустимый Host")
        if not (host.endswith(".trycloudflare.com") or host.startswith("localhost") or host.startswith("127.0.0.1")):
            raise ValueError("Ожидается адрес Cloudflare Quick Tunnel")
        if proto not in ("https", "http"):
            raise ValueError("Недопустимая схема")
        return proto + "://" + host

    def send(self, body, status=200, sid=None):
        data = body if isinstance(body, bytes) else page("VK ID Audio Probe", body)
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        if sid:
            self.send_header("Set-Cookie", "vkid_probe=%s; Path=/; HttpOnly; Secure; SameSite=Lax" % sid)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        sid, session = self.session()
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == CALLBACK_PATH:
            self.callback(sid, session, urllib.parse.parse_qs(parsed.query))
            return
        if parsed.path != "/":
            self.send(page("Не найдено", "<p>Страница не найдена.</p>"), 404, sid)
            return
        try:
            base = self.external_base()
        except ValueError as exc:
            self.send(page("Ошибка адреса", "<p class='bad'>%s</p>" % html.escape(str(exc))), 400, sid)
            return
        redirect_uri = base + CALLBACK_PATH
        body = """
<p>Изолированный стенд для проверки доступа VK ID к аудиозаписям. Используется только Web-приложение VK ID и OAuth 2.1 Authorization Code + PKCE.</p>
<p><b>VK ID Application ID:</b> <code>%s</code></p>
<form method="post" action="/start">
<label>Публичный профиль VK (ссылка или ID)</label><input name="profile" value="%s" placeholder="https://vk.ru/id241688629" required>
<p><b>Базовый домен:</b><br><code>%s</code></p>
<p><b>VK ID Redirect URI:</b><br><code>%s</code></p>
<button type="submit">Войти через VK ID и проверить audio.get</button></form>
<p><small>Стенд не запрашивает пароль, cookies или данные веб-сессии VK. После входа отдельно проверяются собственные аудиозаписи и аудиозаписи указанного профиля.</small></p>
""" % (html.escape(VKID_APP_ID), DEFAULT_PROFILE_ID, html.escape(base.split("://", 1)[1]), html.escape(redirect_uri))
        self.send(page("VK ID Audio Probe", body), sid=sid)

    def do_POST(self):
        sid, session = self.session()
        path = urllib.parse.urlparse(self.path).path
        if path != "/start":
            self.send(page("Не найдено", "<p>Страница не найдена.</p>"), 404, sid)
            return
        length = min(int(self.headers.get("Content-Length", "0")), 8192)
        form = urllib.parse.parse_qs(self.rfile.read(length).decode("utf-8", errors="replace"))
        client_id = VKID_APP_ID
        profile = (form.get("profile") or [""])[0].strip()
        if not client_id.isdigit() or not profile:
            self.send(page("Проверь данные", "<p class='bad'>Не задан VK ID Application ID или не указана ссылка/ID профиля.</p>"), 400, sid)
            return
        try:
            base = self.external_base()
        except ValueError as exc:
            self.send(page("Ошибка адреса", "<p>%s</p>" % html.escape(str(exc))), 400, sid)
            return
        state = secrets.token_urlsafe(32)
        verifier = b64url(secrets.token_bytes(48))
        challenge = b64url(hashlib.sha256(verifier.encode("ascii")).digest())
        redirect_uri = base + CALLBACK_PATH
        session.update({"state": state, "verifier": verifier, "client_id": client_id,
                        "profile": profile, "redirect_uri": redirect_uri, "created": time.time()})
        params = {"response_type": "code", "client_id": client_id, "redirect_uri": redirect_uri,
                  "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
                  "scope": "email"}
        authorize_url = "https://id.vk.ru/authorize?" + urllib.parse.urlencode(params)
        body = "<p>Открой VK ID. После входа вернёшься сюда автоматически.</p><p><a href='%s'>Продолжить в VK ID</a></p><script>location.replace(%s);</script>" % (
            html.escape(authorize_url, quote=True), json.dumps(authorize_url))
        self.send(page("Переход к VK ID", body), sid=sid)

    def callback(self, sid, session, query):
        state = (query.get("state") or [""])[0]
        code = (query.get("code") or [""])[0]
        device_id = (query.get("device_id") or [""])[0]
        error = (query.get("error_description") or query.get("error") or [""])[0]
        if error:
            self.send(page("VK ID: ошибка", "<p class='bad'>%s</p><p><a href='/'>Назад</a></p>" % html.escape(error)), sid=sid)
            return
        if not code or not device_id or not secrets.compare_digest(state, session.get("state", "")):
            self.send(page("Ошибка проверки", "<p class='bad'>Не совпал state или отсутствует code/device_id. Повтори вход.</p>"), 400, sid)
            return
        try:
            params = {"grant_type": "authorization_code", "client_id": session["client_id"],
                      "redirect_uri": session["redirect_uri"], "code_verifier": session["verifier"],
                      "device_id": device_id, "state": state}
            request = urllib.request.Request(
                "https://id.vk.ru/oauth2/auth?" + urllib.parse.urlencode(params),
                data=urllib.parse.urlencode({"code": code}).encode(),
                headers={"Content-Type": "application/x-www-form-urlencoded"}, method="POST")
            with urllib.request.urlopen(request, timeout=20) as response:
                token_data = json.loads(response.read().decode("utf-8"))
            if token_data.get("state") != state:
                raise RuntimeError("VK ID token response вернул несовпадающий state")
            access_token = token_data.get("access_token")
            if not access_token:
                safe_error = {k: v for k, v in token_data.items() if k not in ("access_token", "refresh_token", "id_token")}
                raise RuntimeError("VK ID не вернул access_token: " + json.dumps(safe_error, ensure_ascii=False))
            user_info = self.user_info(session["client_id"], access_token)
            api_identity = api_identity_check(access_token, user_info)
            owner_id = self.resolve_owner(session["profile"], access_token)
            # Check whether the target profile exposes audio markup to anonymous visitors.
            # This request deliberately sends no cookies and no OAuth token.
            public_page = public_audio_page_check(owner_id)
            # Keep the ordinary API baseline separate from the legacy audio method checks.
            own_audio = audio_check(access_token)
            target_audio = audio_check(access_token, owner_id)
            successful = target_audio if target_audio["ok"] else own_audio
            result = {"success": successful["ok"], "owner_id": owner_id,
                      "api_identity": api_identity, "public_page": public_page,
                      "own_audio": own_audio, "target_audio": target_audio,
                      "track_count": successful.get("count", 0),
                      "tracks": successful.get("tracks", []), "user": user_info,
                      "diagnostic": ("Хотя бы один audio.get запрос выполнен успешно."
                                     if successful["ok"] else
                                     "VK ID вход выполнен, но audio.get отклонён и для текущего пользователя, и для целевого профиля.")}
            session["result"] = result
            session.pop("verifier", None)
            session.pop("state", None)
            self.send(page("Результат проверки", self.render_result(result) + "<p><a href='/'>Проверить другой профиль</a></p>"), sid=sid)
        except Exception as exc:
            # Do not log or return the access token or request URL.
            message = str(exc)
            self.send(page("Ошибка проверки", "<p class='bad'>%s</p><p><a href='/'>Повторить</a></p>" % html.escape(message)), 500, sid)

    @staticmethod
    def user_info(client_id, access_token):
        request = urllib.request.Request(
            "https://id.vk.ru/oauth2/user_info?" + urllib.parse.urlencode({"client_id": client_id}),
            data=urllib.parse.urlencode({"access_token": access_token}).encode(),
            headers={"Content-Type": "application/x-www-form-urlencoded"}, method="POST")
        with urllib.request.urlopen(request, timeout=20) as response:
            return json.loads(response.read().decode("utf-8"))

    @staticmethod
    def resolve_owner(profile, access_token):
        match = re.search(r"(?:vk\.com/)?(?:id|club|public)?(-?\d+)", profile)
        if match:
            value = int(match.group(1))
            return -abs(value) if re.search(r"(?:club|public)", profile) else value
        screen_name = profile.rstrip("/").split("/")[-1].split("?")[0].lstrip("@")
        result = api_call("utils.resolveScreenName", {"screen_name": screen_name, "access_token": access_token})
        if "response" not in result:
            raise RuntimeError("Не удалось определить ID профиля: " + json.dumps(result.get("error", result), ensure_ascii=False))
        obj = result["response"]
        owner_id = int(obj["object_id"])
        return -owner_id if obj.get("type") == "group" else owner_id

    @staticmethod
    def render_public_page(check):
        if not check:
            return "<h3>Публичная страница аудио: проверка не выполнена</h3>"
        details = []
        if check.get("http_status") is not None:
            details.append("HTTP: %s" % html.escape(str(check["http_status"])))
        if check.get("audio_markers") is not None:
            details.append("Маркеров аудиозаписей в HTML: %s" %
                           html.escape(str(check["audio_markers"])))
        if check.get("final_url"):
            details.append("Конечный URL: <code>%s</code>" %
                           html.escape(str(check["final_url"])))
        if check.get("ok"):
            heading = "<h3 class='ok'>Публичная страница отдала HTML с аудиомаркерами</h3>"
        else:
            heading = "<h3 class='bad'>Анонимный просмотр аудио не подтверждён</h3>"
        if check.get("login_redirect"):
            details.append("VK перенаправил анонимный запрос на страницу входа.")
        if check.get("error"):
            details.append(html.escape(str(check["error"])))
        return heading + "<p>" + "<br>".join(details) + "</p>"

    @staticmethod
    def render_result(result):
        def render_check(label, check):
            if check.get("ok"):
                return ("<h3 class='ok'>%s: успешно, треков %s</h3>" %
                        (html.escape(label), check.get("count", 0)))
            error = check.get("error", "Неизвестная ошибка")
            if isinstance(error, (dict, list)):
                error = json.dumps(error, ensure_ascii=False, indent=2)
            return ("<h3 class='bad'>%s: ошибка</h3><pre>%s</pre>" %
                    (html.escape(label), html.escape(str(error))))

        parts = [
            "<p>Авторизация: <span class='ok'>успешно</span></p>",
            "<p>Целевой профиль owner_id: <b>%s</b></p>" %
            html.escape(str(result.get("owner_id", "не определён"))),
            render_check("Контрольный запрос users.get (обычный VK API)", result.get("api_identity", {})),
            Handler.render_public_page(result.get("public_page", {})),
            render_check("Аудиозаписи вошедшего пользователя", result.get("own_audio", {})),
            render_check("Аудиозаписи целевого профиля", result.get("target_audio", {})),
        ]
        if result.get("success"):
            parts.insert(0, "<h2 class='ok'>Доступ к audio.get подтверждён</h2>")
            tracks = result.get("tracks", [])
            parts.append("<h3>Пример полученных треков</h3><ol>" +
                         "".join("<li>%s — %s</li>" %
                                 (html.escape(t.get("artist", "")),
                                  html.escape(t.get("title", ""))) for t in tracks) +
                         "</ol>")
        else:
            parts.insert(0, "<h2 class='bad'>Авторизация выполнена, доступ к audio.get не подтверждён</h2>")
            identity = result.get("api_identity", {})
            if identity.get("ok"):
                parts.append("<p class='ok'>Контрольный users.get прошёл: VK API принимает этот токен. "
                             "Ошибка audio.get относится к самому аудиометоду, а не к базовой авторизации.</p>")
            else:
                parts.append("<p class='bad'>Контрольный users.get тоже не прошёл. "
                             "Сначала нужно выяснить совместимость VK ID access_token с обычным VK API.</p>")
            parts.append("<p>Код 3 означает, что API не распознало указанный метод; "
                         "код 23 отдельно обозначает отключённый метод.</p>")
        return "".join(parts)


if __name__ == "__main__":
    print("VK ID Audio Probe listening on http://%s:%s" % (HOST, PORT))
    print("Tokens are kept in process memory only; stop with Ctrl+C.")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
