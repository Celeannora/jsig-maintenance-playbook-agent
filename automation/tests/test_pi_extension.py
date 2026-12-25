"""Exercise the actual Pi extension with a fake session, clock and child process."""

import os
from pathlib import Path
import shutil
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[2]
NODE = shutil.which("node")

# Run the JS-compatible .ts module unmodified. Link only the imports it needs;
# the extension gets neither a real spawn function nor a real timer.
HARNESS = r"""
import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createContext, SourceTextModule, SyntheticModule } from "node:vm";

const root = process.cwd();
const filename = resolve(root, ".pi/extensions/jsig.ts");
const source = readFileSync(filename, "utf8");
const platform = process.argv[2];

async function session({ stdin = true, stdout = true, hasUI = true, cwd = root, args = [] } = {}) {
    const timers = new Set(), calls = [], events = new Map(), commands = new Map();
    const notices = [];
    const ctx = {
        hasUI, cwd, isIdle: () => true, hasPendingMessages: () => false,
        ui: {
            notify(message) { notices.push(message); },
            setStatus() {},
        },
    };
    const pi = {
        registerCommand(name, command) { commands.set(name, command); },
        on(name, callback) { events.set(name, callback); },
    };
    function spawn(executable, args, options) {
        const child = new EventEmitter();
        calls.push({ executable, args: [...args], options, child });
        return child;
    }
    const context = createContext({
        process: { platform, cwd: () => cwd, argv: ["node", "pi", ...args],
                   stdin: { isTTY: stdin }, stdout: { isTTY: stdout } },
        setInterval(callback, ms) {
            const timer = { callback, ms, unref() {} };
            timers.add(timer);
            return timer;
        },
        clearInterval(timer) { timers.delete(timer); },
    });
    const imports = new Map([
        ["node:child_process", { spawn }],
        ["node:path", { dirname, resolve }],
        ["node:url", { fileURLToPath }],
    ]);
    const extension = new SourceTextModule(source, {
        context, initializeImportMeta(meta) { meta.url = pathToFileURL(filename).href; },
    });
    await extension.link(name => {
        const exports = imports.get(name);
        assert.ok(exports, "unexpected extension import: " + name);
        return new SyntheticModule(Object.keys(exports), function () {
            for (const [key, value] of Object.entries(exports)) this.setExport(key, value);
        }, { context });
    });
    await extension.evaluate();
    await extension.namespace.default(pi);
    assert.ok(commands.has("jsig"));
    assert.equal(timers.size, 0, "do not arm before session_start");
    const event = name => events.get(name)({ type: name }, ctx);
    await event("session_start");
    assert.equal(calls.length, 0, "no immediate live cycle");
    return { ctx, calls, timers, event, notices,
             command: args => commands.get("jsig").handler(args, ctx) };
}

function checkLaunch({ executable, args, options }, dry) {
    const windows = platform === "win32";
    assert.equal(executable, windows ? "py.exe" : "python3");
    assert.deepEqual(args, [...(windows ? ["-3"] : []), "-B", "-X", "utf8",
                            resolve(root, "automation/orchestrator.py"), ...(dry ? ["--dry-run"] : [])]);
    assert.equal(options.cwd, root);
    assert.equal(options.shell, false);
    assert.equal(options.stdio, "ignore");
    assert.equal(options.windowsHide, true);
}

for (const config of [
    { stdin: false }, { stdout: false }, { hasUI: false },
    { cwd: resolve(root, "automation") }, { args: ["--mode", "rpc"] },
    { args: ["--mode=rpc"] }, { args: ["--mode=json"] }, { args: ["--mode", "json"] },
    { args: ["--print"] }, { args: ["-p"] },
]) {
    const s = await session(config);
    await s.command("dry-run");
    assert.equal(s.timers.size, 0, JSON.stringify(config));
    assert.equal(s.calls.length, 0, JSON.stringify(config));
}

const s = await session();
assert.equal(s.timers.size, 1);
const [previousTick] = s.timers;
await s.event("session_start");
assert.equal(s.timers.size, 1, "duplicate session event must not stack timers");
await previousTick.callback();
assert.equal(s.calls.length, 0, "a queued callback from the old timer must not run");
const [timer] = s.timers;
assert.equal(timer.ms, 60 * 60 * 1000);
await s.command("status");
assert.match(s.notices.at(-1), /hourly/);
await s.command("start");
assert.equal(s.calls.length, 0, "no manual start or launch on status");
assert.equal(s.timers.size, 1);

s.ctx.isIdle = () => false;
await timer.callback();
await s.command("dry-run");
s.ctx.isIdle = () => true;
s.ctx.hasPendingMessages = () => true;
await timer.callback();
s.ctx.hasPendingMessages = () => false;
assert.equal(s.calls.length, 0, "skip busy ticks rather than queueing them");

await s.command("dry-run");
assert.equal(s.calls.length, 1);
checkLaunch(s.calls[0], true);
await timer.callback();
assert.equal(s.calls.length, 1, "live tick must not overlap dry run");
s.calls[0].child.emit("close", 0);
await timer.callback();
assert.equal(s.calls.length, 2);
checkLaunch(s.calls[1], false);
await s.command("dry-run");
await timer.callback();
assert.equal(s.calls.length, 2, "a live cycle must exclude other runs");
s.calls[1].child.emit("error", new Error("synthetic launch failure"));
await timer.callback();
assert.equal(s.calls.length, 3, "release busy guard after failure");
checkLaunch(s.calls[2], false);
s.calls[1].child.emit("close", 1);
await timer.callback();
assert.equal(s.calls.length, 3, "late close from a failed child cannot clear the next run");
await s.command("stop");
assert.equal(s.timers.size, 0);
s.calls[2].child.emit("close", 0);
await timer.callback();
await s.command("start");
assert.equal(s.timers.size, 0, "removed start command must not re-arm");
assert.equal(s.calls.length, 3);

const shutdown = await session();
assert.equal(shutdown.timers.size, 1);
const [stale] = shutdown.timers;
await shutdown.event("session_shutdown");
await stale.callback();
await shutdown.command("dry-run");
assert.equal(shutdown.timers.size, 0);
assert.equal(shutdown.calls.length, 0);
"""


@unittest.skipUnless(NODE, "Node unavailable; skipping offline Pi extension checks")
class PiExtensionTest(unittest.TestCase):
    def test_session_lifecycle(self):
        for platform in ("linux", "win32"):
            with self.subTest(platform=platform):
                env = {k: v for k, v in os.environ.items() if not k.startswith("NODE_")}
                result = subprocess.run(
                    [NODE, "--experimental-vm-modules", "--input-type=module", "-", platform],
                    cwd=ROOT, env=env, input=HARNESS, text=True, encoding="utf-8",
                    capture_output=True, timeout=15,
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
