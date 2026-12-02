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
API_VERSION = os.getenv("VK_API_VERSION", "5.289")
CALLBACK_PATH = "/vkid/callback"
SESSIONS = {}


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def api_call(method, params):
    query = urllib.parse.urlencode({**params, "v": API_VERSION})
    request = urllib.request.Request(
        "https://api.vk.com/method/" + method + "?" + query,
        headers={"User-Agent": "VKIDAudioProbe/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        return json.loads(exc.read().decode("utf-8", errors="replace") or "{}")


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
<p>Изолированный стенд: авторизация VK ID и проверка доступа к аудиозаписям публичного профиля.</p>
<form method="post" action="/start">
<label>VK ID Application ID</label><input name="client_id" inputmode="numeric" placeholder="ID веб-приложения VK ID" required>
<label>Публичный профиль VK (ссылка или ID, например id123456)</label><input name="profile" placeholder="https://vk.com/id123456" required>
<p><b>Базовый домен:</b><br><code>%s</code></p>
<p><b>Redirect URI:</b><br><code>%s</code></p>
<button type="submit">Войти через VK ID и проверить аудио</button></form>
<p><small>Сначала добавь показанные домен и Redirect URI в настройках Web-приложения VK ID. Код обменивается на токен с PKCE. Токен хранится только в памяти локального процесса.</small></p>
""" % (html.escape(base.split("://", 1)[1]), html.escape(redirect_uri))
        self.send(page("VK ID Audio Probe", body), sid=sid)

    def do_POST(self):
        sid, session = self.session()
        if urllib.parse.urlparse(self.path).path != "/start":
            self.send(page("Не найдено", "<p>Страница не найдена.</p>"), 404, sid)
            return
        length = min(int(self.headers.get("Content-Length", "0")), 8192)
        form = urllib.parse.parse_qs(self.rfile.read(length).decode("utf-8", errors="replace"))
        client_id = (form.get("client_id") or [""])[0].strip()
        profile = (form.get("profile") or [""])[0].strip()
        if not client_id.isdigit() or not profile:
            self.send(page("Проверь данные", "<p class='bad'>Нужен числовой Application ID и ссылка/ID профиля.</p>"), 400, sid)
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
            owner_id = self.resolve_owner(session["profile"], access_token)
            audio = api_call("audio.get", {"owner_id": owner_id, "count": 30, "access_token": access_token})
            if "response" in audio:
                tracks = audio["response"].get("items", [])
                result = {"success": True, "owner_id": owner_id, "track_count": len(tracks),
                          "tracks": [{"artist": t.get("artist", ""), "title": t.get("title", "")} for t in tracks[:30]],
                          "user": user_info}
            else:
                result = {"success": False, "owner_id": owner_id, "api_error": audio.get("error", audio),
                          "user": user_info, "diagnostic": "VK ID вход выполнен, но VK audio.get не вернул аудиозаписи."}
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
    def render_result(result):
        if result.get("success"):
            tracks = "".join("<li>%s — %s</li>" % (html.escape(t["artist"]), html.escape(t["title"])) for t in result.get("tracks", [])) or "<li>Список пуст</li>"
            return ("<h2 class='ok'>VK ID: вход выполнен, audio.get успешен</h2>"
                    "<p>Профиль owner_id: <b>%s</b>; получено треков: <b>%s</b></p>" %
                    (result["owner_id"], result["track_count"]) + "<ol>" + tracks + "</ol>")
        error = result.get("api_error", "Неизвестная ошибка")
        if isinstance(error, (dict, list)):
            error = json.dumps(error, ensure_ascii=False, indent=2)
        return ("<h2 class='bad'>VK ID вход выполнен, доступ к аудио не подтверждён</h2>"
                "<p>%s</p><p>Профиль owner_id: %s</p><pre>%s</pre>" %
                (html.escape(result.get("diagnostic", "Ошибка")), html.escape(str(result.get("owner_id", "не определён"))),
                 html.escape(str(error))))


if __name__ == "__main__":
    print("VK ID Audio Probe listening on http://%s:%s" % (HOST, PORT))
    print("Tokens are kept in process memory only; stop with Ctrl+C.")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
