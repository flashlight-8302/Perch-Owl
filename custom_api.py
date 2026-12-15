"""OpenAI-compatible summary provider. Credentials arrive only on stdin."""
import hashlib
import json
import socket
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

import summary_usage


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def base_url(raw):
    address = raw.strip().rstrip("/")
    try:
        url = urlsplit(address)
        host = url.hostname
        _ = url.port
    except ValueError:
        raise ValueError("请检查 API 地址") from None
    if (not host or url.username is not None or url.query or url.fragment
            or "\\" in address or any(c.isspace() for c in address)):
        raise ValueError("请填写 API 基础地址，去掉密钥和查询参数")
    if url.scheme != "https" and not (url.scheme == "http" and host in ("localhost", "127.0.0.1", "::1")):
        raise ValueError("远程地址请使用 HTTPS，本机可用 HTTP")
    for suffix in ("/chat/completions", "/models"):
        if address.endswith(suffix):
            address = address[:-len(suffix)]
    if not urlsplit(address).path:
        address += "/v1"
    return address


def namespace(url):
    return "api:" + hashlib.sha256(url.encode()).hexdigest() + ":"


def request(profile, route, payload=None):
    url = base_url(profile["address"])
    key = profile.get("key", "").strip()
    if key and (not key.isascii() or not key.isprintable()):
        raise ValueError("请检查 API Key 格式")
    headers = {"Accept": "application/json"}
    if key:
        headers["Authorization"] = "Bearer " + key
    body = None
    if payload is not None:
        headers["Content-Type"] = "application/json"
        body = json.dumps(payload).encode()
    try:
        req = Request(url + "/" + route, data=body, headers=headers)
        with build_opener(NoRedirect()).open(req, timeout=15 if body is None else 90) as response:
            data = response.read(4 * 1024 * 1024 + 1)
        if len(data) > 4 * 1024 * 1024:
            raise RuntimeError("API 返回内容过大")
        return json.loads(data)
    except HTTPError as error:
        messages = {401: "密钥无效，请检查 API Key", 403: "密钥没有访问权限",
                    404: "请检查接口路径和模型名", 429: "请求受限，请检查额度"}
        raise RuntimeError(messages.get(error.code, "接口请求失败（HTTP %d）" % error.code)) from None
    except (TimeoutError, socket.timeout):
        raise RuntimeError("API 请求超时") from None
    except URLError:
        raise RuntimeError("无法连接 API，请检查地址和证书") from None
    except (ValueError, UnicodeError):
        raise RuntimeError("API 响应格式异常，请检查基础地址") from None


def models(profile):
    result = request(profile, "models")
    data = result.get("data") if isinstance(result, dict) else result
    if not isinstance(data, list):
        raise RuntimeError("未识别模型列表，可手动输入模型名")
    names = {item.get("id") for item in data if isinstance(item, dict)
             and isinstance(item.get("id"), str) and item["id"].strip() and len(item["id"]) <= 256}
    if not names:
        raise RuntimeError("接口未列出模型，可手动输入模型名")
    return sorted(names)


def complete(profile, model, prompt):
    result = request(profile, "chat/completions", {
        "model": model, "messages": [{"role": "user", "content": prompt}], "stream": False
    })
    try:
        answer = result["choices"][0]["message"]["content"]
    except (KeyError, IndexError, TypeError):
        raise RuntimeError("请确认模型支持 Chat Completions") from None
    if not isinstance(answer, str) or not answer.strip():
        raise RuntimeError("模型没有返回正文")
    return summary_usage.completion(answer.strip()[:6000], model, result.get("model"), result.get("usage"))
