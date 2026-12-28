// Recibe el comprobante de una transferencia pendiente y lo guarda en el bucket privado "receipts".
import { cors, db, json } from "../_shared/common.ts";

const MAX = 5 * 1024 * 1024;

// El tipo se decide por el contenido del archivo, no por lo que declara el navegador.
function sniff(b: Uint8Array): [string, string] | null {
  const at = (i: number, s: string) => [...s].every((c, k) => b[i + k] === c.charCodeAt(0));
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return ["image/jpeg", "jpg"];
  if (b[0] === 0x89 && at(1, "PNG")) return ["image/png", "png"];
  if (at(0, "RIFF") && at(8, "WEBP")) return ["image/webp", "webp"];
  if (at(0, "%PDF-")) return ["application/pdf", "pdf"];
  return null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Método no permitido" }, 405);
  try {
    if (Number(req.headers.get("content-length") || 0) > MAX + 100_000) {
      return json({ error: "El comprobante debe pesar menos de 5 MB." }, 413);
    }
    const form = await req.formData();
    const id = String(form.get("id") || ""), file = form.get("file");
    if (!/^[0-9a-f-]{36}$/i.test(id) || !(file instanceof File)) return json({ error: "Falta el comprobante." }, 400);
    if (!file.size || file.size > MAX) return json({ error: "El comprobante debe pesar menos de 5 MB." }, 400);
    const bytes = new Uint8Array(await file.arrayBuffer());
    const kind = sniff(bytes);
    if (!kind) return json({ error: "Subí una imagen (JPG, PNG, WEBP) o un PDF." }, 400);

    const { data: d, error } = await db().from("donations").select("id,provider,status,receipt_path").eq("id", id).maybeSingle();
    if (error) throw error;
    if (!d || d.provider !== "transfer" || d.status !== "pending") return json({ error: "No encontramos esa donación." }, 404);
    if (d.receipt_path) return json({ error: "Ya recibimos un comprobante para esta donación." }, 409);

    const path = `${id}.${kind[1]}`;
    const up = await db().storage.from("receipts").upload(path, bytes, { contentType: kind[0], upsert: true });
    if (up.error) throw up.error;
    const { error: e2 } = await db().from("donations").update({ receipt_path: path }).eq("id", id);
    if (e2) throw e2;
    return json({ ok: true });
  } catch (e) {
    console.error(e);
    return json({ error: "No pudimos subir el comprobante. Probá de nuevo." }, 500);
  }
});
