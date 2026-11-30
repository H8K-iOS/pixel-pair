import { HttpsError } from "firebase-functions/https";

/**
 * Ошибки callable-функций. `details.reason` читает клиент (FirebasePairingService)
 * и превращает в PairingError с русским текстом.
 */
export type ErrorReason =
  | "unauthenticated"
  | "invalid-input"
  | "already-paired"
  | "code-not-found"
  | "code-expired"
  | "pair-full"
  | "own-code"
  | "not-in-pair"
  | "pair-not-active";

const codes: Record<ErrorReason, ConstructorParameters<typeof HttpsError>[0]> = {
  unauthenticated: "unauthenticated",
  "invalid-input": "invalid-argument",
  "already-paired": "failed-precondition",
  "code-not-found": "not-found",
  "code-expired": "failed-precondition",
  "pair-full": "already-exists",
  "own-code": "invalid-argument",
  "not-in-pair": "failed-precondition",
  "pair-not-active": "failed-precondition",
};

export function fail(reason: ErrorReason, message: string = reason): never {
  throw new HttpsError(codes[reason], message, { reason });
}
