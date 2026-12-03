// Onaylanan medya R2'de gerçekten var mı (RAPOR-4 #2, #8; migration 129).
// `media_confirm` istemcinin sözüne güveniyor; cron bu satırları HEAD'ler.
// Presign `content-length`'i imzaladığı için var olan nesnenin boyutu
// rezervasyonla aynıdır: boyutu tutmayan ya da hiç olmayan satır sahte onaydır.

export interface VerifyRow {
  r2_key: string;
  bytes: number;
  canary: boolean;
}

export type HeadFn = (key: string) => Promise<{ size: number } | null>;

export interface VerifyPlan {
  ok: string[];
  bad: string[];
  /** Tur hiçbir şey yazmadan durmalı: R2 bağlaması yanlış görünüyor. */
  abort: string | null;
}

/** İlk turda (kanarya yok) partinin çoğu "yok" çıkarsa silme yapılmaz. */
const FIRST_RUN_BAD_LIMIT = 10;

export async function planMediaVerify(rows: VerifyRow[], head: HeadFn): Promise<VerifyPlan> {
  const canaries = rows.filter((r) => r.canary);
  for (const c of canaries) {
    // Hata fırlatırsa tur zaten düşer; null ise bucket yanlış ya da boş.
    if (!(await head(c.r2_key))) {
      return { ok: [], bad: [], abort: `canary_missing:${c.r2_key}` };
    }
  }

  const ok: string[] = [];
  const bad: string[] = [];
  for (const r of rows) {
    if (r.canary) continue;
    let obj: { size: number } | null;
    try {
      obj = await head(r.r2_key);
    } catch {
      continue; // geçici hata: satır bir sonraki tura kalır
    }
    if (obj && obj.size === Number(r.bytes)) ok.push(r.r2_key);
    else bad.push(r.r2_key);
  }

  if (canaries.length === 0 && ok.length === 0 && bad.length > FIRST_RUN_BAD_LIMIT) {
    return { ok: [], bad: [], abort: `first_run_all_missing:${bad.length}` };
  }
  return { ok, bad, abort: null };
}
