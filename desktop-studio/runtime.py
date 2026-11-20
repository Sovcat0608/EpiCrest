"""Local-only host for the shipped Epicast Lua and the verified model renderer."""
import json
import os
import subprocess
import threading
from urllib.parse import urlencode
from functools import lru_cache
from pathlib import Path
from queue import Queue, Empty
from urllib.request import ProxyHandler, build_opener

from lupa.lua54 import LuaRuntime, lua_type

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


class Assets:
    def __init__(self):
        self.process = subprocess.Popen(
            ["node", str(HERE / "assets.cjs")], cwd=ROOT, stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        ready = Queue()
        threading.Thread(target=lambda: ready.put(self.process.stdout.readline()), daemon=True).start()
        try:
            info = ready.get(timeout=45).strip()
            if not info.startswith("{"):
                raise RuntimeError(info or "Forever asset service exited during startup")
            data = json.loads(info)
            self.url = "http://127.0.0.1:" + str(data["port"])
            self.build = data["build"]
        except (Exception, KeyboardInterrupt):
            self.close()
            raise

    @lru_cache(maxsize=512)
    def model(self, model_id):
        with build_opener(ProxyHandler({})).open(self.url + "/api/model?id=" + str(int(model_id)), timeout=10) as f:
            return json.load(f)

    def close(self):
        if self.process.poll() is None:
            self.process.stdin.close()
            try:
                self.process.wait(3)
            except subprocess.TimeoutExpired:
                self.process.terminate()
                self.process.wait()

    @lru_cache(maxsize=512)
    def spell(self, value):
        field="id" if isinstance(value,int) or str(value).isdigit() else "name"
        with build_opener(ProxyHandler({})).open(self.url + "/api/spell?" + urlencode({field:value}), timeout=4) as response:
            return json.load(response)

    def interface_asset(self, file_id):
        with build_opener(ProxyHandler({})).open(self.url + "/api/interface?id=" + str(int(file_id)), timeout=4) as response:
            return response.read()


def unpacked(value):
    if lua_type(value) != "table":
        return value
    if len(value) or not list(value.keys()):
        return [unpacked(value[i]) for i in range(1, len(value) + 1)]
    return {key: unpacked(v) for key, v in value.items()}


class Runtime:
    def __init__(self, assets, saved=None, layout=None):
        self.lua = LuaRuntime(unpack_returned_tuples=True, register_eval=False)
        self.lua.execute((ROOT / "tests/mock.lua").read_text(encoding="utf-8-sig"))
        self.lua.execute((HERE / "host.lua").read_text(encoding="utf-8"))
        self.host = self.lua.globals().Desktop
        self.errors = {}
        def bounds(model_id):
            try:
                return self.lua.table_from(assets.model(model_id)["metadata"]["bounds"])
            except Exception as exc:
                self.errors[model_id] = str(exc)
                return None
        self.host.modelBounds = bounds
        self.E = self.lua.table()
        for name in (ROOT / "Epicast.toc").read_text().splitlines():
            if name.endswith(".lua"):
                self.lua.execute((ROOT / name).read_text(encoding="utf-8-sig"), "Epicast", self.E, name=name)
        self.host.start(self.E, self.lua.table_from(saved or {}, recursive=True),
                        self.lua.table_from(layout or {}, recursive=True))

    def scene(self, dt, *playfield):
        return unpacked(self.host.scene(dt, *playfield))

    def interface(self):
        widgets, stage, width, height = self.host.ui()
        return unpacked(widgets), unpacked(stage), width, height

