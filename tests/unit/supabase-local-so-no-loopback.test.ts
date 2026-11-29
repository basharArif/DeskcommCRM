/** O Supabase local publicava :54321/:54322 em 0.0.0.0: a rede lia o schema REST sem chave. */
import { execFileSync } from "node:child_process";
import { chmodSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const dirs: string[] = [];
afterEach(() => dirs.splice(0).forEach((d) => rmSync(d, { recursive: true, force: true })));

function start(env: Record<string, string> = {}): string[] {
  const root = mkdtempSync(join(tmpdir(), "supa-bind-"));
  dirs.push(root);
  for (const d of ["scripts", "supabase/migrations", "bin"]) mkdirSync(join(root, d), { recursive: true });
  copyFileSync("scripts/local-supabase.sh", join(root, "scripts/local-supabase.sh"));
  writeFileSync(join(root, "supabase/baseline.sql"), "");
  const log = join(root, "chamadas.log");
  const stubs = {
    npx: `echo "npx $*" >>"${log}"; case "$*" in *status*) echo '{"DB_URL":"postgresql://x"}';; esac`,
    docker: `echo "docker $*" >>"${log}"; [ "$1 $2" != "network inspect" ]`,
  };
  for (const [name, body] of Object.entries(stubs)) {
    writeFileSync(join(root, "bin", name), `#!/bin/sh\n${body}\n`);
    chmodSync(join(root, "bin", name), 0o755);
  }
  execFileSync("bash", [join(root, "scripts/local-supabase.sh"), "start"], {
    env: { PATH: `${join(root, "bin")}:${process.env.PATH}`, ...env } as unknown as NodeJS.ProcessEnv,
    stdio: "pipe",
  });
  return readFileSync(log, "utf8").split("\n");
}

const criacao = (l: string) => l.startsWith("docker network create");

describe("local-supabase.sh start", () => {
  it("sobe numa rede que só publica no loopback", () => {
    const chamadas = start();
    const rede = chamadas.find(criacao) ?? "";
    expect(rede).toContain("com.docker.network.bridge.host_binding_ipv4=127.0.0.1");
    const nome = rede.split(" ").at(-1);
    expect(chamadas).toContain(`npx --yes supabase start --network-id ${nome}`);
  });

  it("só atende a rede quando quem chama pede", () => {
    const rede = start({ SUPABASE_BIND_ADDRESS: "0.0.0.0" }).find(criacao);
    expect(rede).toContain("host_binding_ipv4=0.0.0.0");
  });

  it("a stack de VM, que usa o IP da rede, pede", () => {
    for (const arquivo of ["scripts/local-stack.sh", "ubuntu-local-installer.sh"]) {
      expect(readFileSync(arquivo, "utf8")).toContain('SUPABASE_BIND_ADDRESS="${SUPABASE_BIND_ADDRESS:-0.0.0.0}"');
    }
  });
});
