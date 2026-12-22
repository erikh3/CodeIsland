import { afterAll, describe, expect, test } from "bun:test";
import { mkdtempSync, rmSync } from "fs";
import { createServer } from "net";
import { tmpdir } from "os";
import { join } from "path";

// A stand-in for CodeIsland's socket — never the real one — and a HOME with
// no bridge, so nothing here can reach a running CodeIsland. The module reads
// both while loading, so they are set before the import.
const dir = mkdtempSync(join(tmpdir(), "codeisland-omp-tern-"));
const socketPath = join(dir, "island.sock");
const received: Record<string, unknown>[] = [];
const island = createServer((sock) => {
  let buf = "";
  sock.on("data", (d) => {
    buf += d;
  });
  sock.on("end", () => {
    received.push(JSON.parse(buf));
  });
});
await new Promise<void>((resolve) => island.listen(socketPath, resolve));

const saved = {
  CODEISLAND_SOCKET_PATH: process.env.CODEISLAND_SOCKET_PATH,
  HOME: process.env.HOME,
  TERN_PANE: process.env.TERN_PANE,
  TERN_WINDOW_KEY: process.env.TERN_WINDOW_KEY,
};
process.env.CODEISLAND_SOCKET_PATH = socketPath;
process.env.HOME = dir;

const { default: codeislandExtension } = await import(
  "../../Sources/CodeIsland/Resources/codeisland-omp?tern-tests"
);

afterAll(async () => {
  for (const [key, value] of Object.entries(saved)) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
  await new Promise<void>((resolve) => island.close(() => resolve()));
  rmSync(dir, { recursive: true, force: true });
});

interface FakeSchema {
  optional: () => FakeSchema;
  describe: () => FakeSchema;
  refine: () => FakeSchema;
  min: () => FakeSchema;
}

function fakeSchema(): FakeSchema {
  const schema: FakeSchema = {
    optional: () => schema,
    describe: () => schema,
    refine: () => schema,
    min: () => schema,
  };
  return schema;
}

class FakeAskTool {
  readonly label = "Ask";
  readonly description = "Native Ask";
  constructor(_session: unknown) {}
}
type Handler = (event: unknown, ctx: unknown) => unknown;

/** One OMP session with this extension bound to it; returns a way to fire its events. */
function session(sessionId: string) {
  const handlers = new Map<string, Handler>();
  codeislandExtension({
    zod: {
      string: fakeSchema,
      number: fakeSchema,
      boolean: fakeSchema,
      array: fakeSchema,
      object: fakeSchema,
    },
    pi: { AskTool: FakeAskTool, settings: {} },
    getSessionName: () => "Tern session",
    registerTool: () => undefined,
    on: (name: string, handler: Handler) => {
      handlers.set(name, handler);
    },
  } as never);
  const ctx = {
    cwd: "/repo",
    hasUI: false,
    sessionManager: {
      getSessionId: () => sessionId,
      getSessionFile: () => null,
      getEntries: () => [],
    },
  };
  return async (name: string, event: Record<string, unknown> = {}) => {
    await handlers.get(name)?.({ type: name, ...event }, ctx);
  };
}

async function payloadsFor(sessionId: string, count: number) {
  const mine = () => received.filter((p) => p.session_id === sessionId);
  for (let i = 0; i < 300 && mine().length < count; i++) {
    await new Promise((r) => setTimeout(r, 10));
  }
  return mine();
}

describe("a Tern pane's identity reaches CodeIsland", () => {
  test("SessionStart carries TERN_PANE and TERN_WINDOW_KEY in _env", async () => {
    process.env.TERN_PANE = "12884901931";
    process.env.TERN_WINDOW_KEY = "window-2";
    try {
      const fire = session("tern-1");
      await fire("session_start");
      const payloads = await payloadsFor("pi-tern-1", 1);
      expect(payloads).toHaveLength(1);
      expect(payloads[0]._env).toMatchObject({
        TERN_PANE: "12884901931",
        TERN_WINDOW_KEY: "window-2",
      });
    } finally {
      delete process.env.TERN_PANE;
      delete process.env.TERN_WINDOW_KEY;
    }
  });
});
