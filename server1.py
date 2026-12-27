import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from flask import Flask, jsonify, request


app = Flask(__name__)
cache = {}
API_KEY = os.environ.get("POLY_API_KEY", "")
TIMEOUT_SECONDS = 30


def authorized():
    if not API_KEY:
        return True
    return request.headers.get("X-Api-Key") == API_KEY


def payload():
    if request.is_json:
        data = request.get_json(silent=True) or {}
        if isinstance(data, dict):
            return data
    return {}


def source_from_payload(data):
    code = data.get("code")
    if code is None:
        code = data.get("source")
    if code is None:
        code = data.get("content")
    if code is None:
        code = data.get("data")
    return code if isinstance(code, str) else ""


def marker_object(text):
    marker = "POLY_PARTS:"
    position = text.find(marker)
    if position < 0:
        return None

    remainder = text[position + len(marker):].lstrip()
    if remainder.startswith("("):
        remainder = remainder[1:].lstrip()

    decoder = json.JSONDecoder()
    try:
        value, _ = decoder.raw_decode(remainder)
        if isinstance(value, (dict, list)):
            return value
    except json.JSONDecodeError:
        pass

    match = re.search(r"POLY_PARTS:\s*(\{.*\})", text, re.DOTALL)
    if match:
        try:
            value = json.loads(match.group(1))
            if isinstance(value, dict):
                return value
        except json.JSONDecodeError:
            pass
    return None


def cache_key(route, source):
    digest = hashlib.sha256()
    digest.update(route.encode("utf-8"))
    digest.update(b"\0")
    digest.update(source.encode("utf-8"))
    return digest.hexdigest()


def make_result(completed, code=""):
    stdout = completed.stdout if hasattr(completed, "stdout") else ""
    stderr = completed.stderr if hasattr(completed, "stderr") else ""
    stdout = stdout or ""
    stderr = stderr or ""
    result = {
        "success": completed.returncode == 0,
        "returncode": completed.returncode,
        "stdout": stdout,
        "stderr": stderr,
    }
    parts = marker_object(stdout)
    if parts is not None:
        result["parts"] = parts
    return result


def execute(command, source, cwd=None, input_text=None):
    try:
        completed = subprocess.run(
            command,
            input=input_text,
            cwd=cwd,
            capture_output=True,
            text=True,
            timeout=TIMEOUT_SECONDS,
        )
    except subprocess.TimeoutExpired as exc:
        return {
            "success": False,
            "returncode": -1,
            "stdout": exc.stdout or "",
            "stderr": (exc.stderr or "") + "\nExecution timed out.",
        }
    except FileNotFoundError as exc:
        return {
            "success": False,
            "returncode": -1,
            "stdout": "",
            "stderr": str(exc),
        }
    return make_result(completed, source)


def cached_run(route, source, runner):
    key = cache_key(route, source)
    if key in cache:
        result = dict(cache[key])
        result["cached"] = True
        return jsonify(result)

    result = runner()
    if result.get("success"):
        cache[key] = dict(result)
    result["cached"] = False
    return jsonify(result)


def require_authorization():
    if not authorized():
        return jsonify({"success": False, "error": "Unauthorized"}), 401
    return None


@app.get("/")
def index():
    return jsonify({"service": "PolyRunner", "status": "ok"})


@app.post("/run")
def run_python():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)
    return cached_run("/run", source, lambda: execute(
        [sys.executable, "-"], source, input_text=source
    ))


@app.post("/run/js")
def run_javascript():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)
    return cached_run("/run/js", source, lambda: execute(
        ["node", "-e", source], source
    ))


@app.post("/run/cpp")
def run_cpp():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)

    def runner():
        with tempfile.TemporaryDirectory() as directory:
            cpp = Path(directory) / "main.cpp"
            binary = Path(directory) / "main"
            cpp.write_text(source, encoding="utf-8")
            compile_result = execute(
                ["clang++", "-O2", str(cpp), "-o", str(binary)],
                source,
                cwd=directory,
            )
            if not compile_result["success"]:
                compile_result["stage"] = "compile"
                return compile_result
            run_result = execute([str(binary)], source, cwd=directory)
            run_result["stage"] = "run"
            return run_result

    return cached_run("/run/cpp", source, runner)


@app.post("/run/rust")
def run_rust():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)

    def runner():
        with tempfile.TemporaryDirectory() as directory:
            rust = Path(directory) / "main.rs"
            binary = Path(directory) / "main"
            rust.write_text(source, encoding="utf-8")
            compile_result = execute(
                ["rustc", "-O", str(rust), "-o", str(binary)],
                source,
                cwd=directory,
            )
            if not compile_result["success"]:
                compile_result["stage"] = "compile"
                return compile_result
            run_result = execute([str(binary)], source, cwd=directory)
            run_result["stage"] = "run"
            return run_result

    return cached_run("/run/rust", source, runner)


@app.post("/run/dart")
def run_dart():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)

    def runner():
        with tempfile.TemporaryDirectory() as directory:
            dart_file = Path(directory) / "main.dart"
            dart_file.write_text(source, encoding="utf-8")
            return execute(["dart", "run", str(dart_file)], source, cwd=directory)

    return cached_run("/run/dart", source, runner)


@app.post("/run/xml")
def run_xml():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)

    def runner():
        parts = []
        try:
            root = ET.fromstring(source)
            candidates = list(root.iter()) if root.tag.lower().endswith("part") else []
            candidates.extend(element for element in root.iter() if element.tag.lower().endswith("part"))
            seen = set()
            for element in candidates:
                if id(element) in seen:
                    continue
                seen.add(id(element))
                item = dict(element.attrib)
                if element.text and element.text.strip():
                    item["text"] = element.text.strip()
                parts.append(item)
        except ET.ParseError as exc:
            return {
                "success": False,
                "returncode": -1,
                "stdout": "",
                "stderr": f"XML parse error: {exc}",
                "parts": [],
            }
        return {
            "success": True,
            "returncode": 0,
            "stdout": "",
            "stderr": "",
            "parts": parts,
        }

    return cached_run("/run/xml", source, runner)


@app.post("/run/snail")
def run_snail():
    unauthorized = require_authorization()
    if unauthorized:
        return unauthorized
    data = payload()
    source = source_from_payload(data)

    def runner():
        match = re.search(r"POLY_PARTS:\s*(\(?\{.*?\}\)?)", source, re.DOTALL)
        if not match:
            return {
                "success": False,
                "returncode": -1,
                "stdout": "",
                "stderr": "Missing POLY_PARTS:{...} marker",
                "parts": {},
            }
        encoded = match.group(1).strip()
        if encoded.startswith("(") and encoded.endswith(")"):
            encoded = encoded[1:-1].strip()
        try:
            parts = json.loads(encoded)
        except json.JSONDecodeError as exc:
            return {
                "success": False,
                "returncode": -1,
                "stdout": "",
                "stderr": f"Invalid POLY_PARTS JSON: {exc}",
                "parts": {},
            }
        return {
            "success": True,
            "returncode": 0,
            "stdout": match.group(0),
            "stderr": "",
            "parts": parts,
        }

    return cached_run("/run/snail", source, runner)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
