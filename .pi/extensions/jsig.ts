// One interactive session per checkout. The Python runner owns the shared
// lock, model isolation, logs, verification and publication policy.
import { spawn } from "node:child_process";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const runner = resolve(root, "automation/orchestrator.py");

function interactive(ctx) {
  return ctx.hasUI && process.stdin.isTTY && process.stdout.isTTY &&
    resolve(ctx.cwd) === root && !process.argv?.some((arg, i, args) =>
      ["-p", "--print", "--mode=rpc", "--mode=json"].includes(arg) ||
      (arg === "--mode" && ["rpc", "json"].includes(args[i + 1])));
}

export default function jsig(pi) {
  let timer;
  let session;
  let running = false;
  let last = "waiting for first tick";

  function status() {
    return `JSIG: ${timer ? "hourly" : "stopped"} | ${running ? "running" : last}`;
  }

  function report(level = "info") {
    if (!session) return;
    session.ui.setStatus("jsig", status());
    session.ui.notify(status(), level);
  }

  function run(dry) {
    if (!session || !interactive(session)) return;
    if (running || !session.isIdle() || session.hasPendingMessages()) {
      session.ui.notify("JSIG: skipped, Pi or runner busy", "warning");
      return;
    }

    const windows = process.platform === "win32";
    const args = windows ? ["-3"] : [];
    args.push("-B", "-X", "utf8", runner);
    if (dry) args.push("--dry-run");
    const label = dry ? "dry-run" : "cycle";
    const owner = session;
    running = true;
    report();
    let finished = false;
    function finish(ok) {
      if (finished) return; // A spawn error may also emit close.
      finished = true;
      running = false;
      last = ok ? `${label} completed` : `${label} failed; check runner logs`;
      if (owner === session) report(ok ? "info" : "error");
    }
    try {
      const child = spawn(windows ? "py.exe" : "python3", args, {
        cwd: root, shell: false, windowsHide: true, stdio: "ignore",
      });
      child.once("error", () => finish(false));
      child.once("close", code => finish(code === 0));
    } catch {
      finish(false);
    }
  }

  function stop() {
    if (timer) clearInterval(timer);
    timer = undefined;
  }

  pi.on("session_start", (_event, ctx) => {
    stop();
    session = undefined;
    if (!interactive(ctx)) return;
    session = ctx;
    last = "waiting for first tick";
    const tick = setInterval(() => {
      if (timer === tick && session === ctx) run(false);
    }, 60 * 60 * 1000);
    timer = tick;
    timer.unref?.();
    ctx.ui.setStatus("jsig", status());
    ctx.ui.notify("JSIG: first live cycle in one hour, then hourly. Approved Drafts may be committed and pushed. /jsig stop cancels future cycles.", "info");
  });

  pi.on("session_shutdown", () => {
    stop();
    session = undefined;
  });

  pi.registerCommand("jsig", {
    description: "Hourly JSIG maintenance: status | dry-run | stop",
    async handler(args, ctx) {
      if (!session || !interactive(ctx)) return;
      switch (args.trim()) {
        case "":
        case "status":
          report();
          break;
        case "dry-run":
          run(true);
          break;
        case "stop":
          stop();
          last = "no future cycles this session";
          report();
          break;
        default:
          ctx.ui.notify("Usage: /jsig status | dry-run | stop", "warning");
      }
    },
  });
}
