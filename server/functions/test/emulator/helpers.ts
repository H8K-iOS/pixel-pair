import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { getApps, initializeApp } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";

export const PROJECT_ID = "demo-pixel-pair";

export function adminDb(): Firestore {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error("Запускай через `npm run test:emulator`: нужен FIRESTORE_EMULATOR_HOST");
  }
  if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
  return getFirestore();
}

export async function clearFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const response = await fetch(`http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`, {
    method: "DELETE",
  });
  if (!response.ok) throw new Error(`clear failed: ${response.status}`);
}

export function rulesSource(): string {
  return readFileSync(fileURLToPath(new URL("../../../firestore.rules", import.meta.url)), "utf8");
}

export function emulatorHostPort(): { host: string; port: number } {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080").split(":");
  return { host, port: Number(port) };
}

/** Ожидать HttpsError с details.reason. */
export async function expectReason(promise: Promise<unknown>, reason: string): Promise<void> {
  try {
    await promise;
  } catch (error) {
    const details = (error as { details?: { reason?: string } }).details;
    if (details?.reason === reason) return;
    throw new Error(`ожидалась ошибка ${reason}, а пришла ${String(error)}`);
  }
  throw new Error(`ожидалась ошибка ${reason}, а вызов прошёл`);
}
