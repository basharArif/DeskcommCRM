/** GHSA-mfr8-8qww-v76h: next >= 16.3.0 <= 16.4.4 vaza root params via unstable_cache. */
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const doAviso = (versao: string) => {
  const [maior, menor, patch] = versao.split(".").map(Number);
  return maior === 16 && (menor === 3 || (menor === 4 && patch! <= 4));
};

describe("next fora da faixa vulnerável", () => {
  it("o lockfile não resolve nenhum next afetado", () => {
    const versoes = [...readFileSync("pnpm-lock.yaml", "utf8").matchAll(/^  next@(\d+\.\d+\.\d+)/gm)].map((m) => m[1]!);
    expect(versoes.length).toBeGreaterThan(0);
    expect(versoes.filter(doAviso)).toEqual([]);
  });
});
