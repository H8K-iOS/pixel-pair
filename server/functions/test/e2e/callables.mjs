// Сквозная проверка на эмуляторах auth + firestore + functions:
// анонимный вход → createPair → joinPair → событие → триггер onEventCreated.
// Запуск: npm run test:e2e
const project = "demo-pixel-pair";
const region = "europe-west1";
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? "127.0.0.1:9099";
const fsHost = process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080";
const fnHost = "127.0.0.1:5001";

async function signUp() {
  const r = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ returnSecureToken: true }),
  });
  const j = await r.json();
  return { uid: j.localId, token: j.idToken };
}

async function call(name, user, data) {
  const r = await fetch(`http://${fnHost}/${project}/${region}/${name}`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${user.token}` },
    body: JSON.stringify({ data }),
  });
  const j = await r.json();
  if (j.error) throw Object.assign(new Error(j.error.message), j.error);
  return j.result;
}

async function getDoc(path, user) {
  const r = await fetch(`http://${fsHost}/v1/projects/${project}/databases/(default)/documents/${path}`, {
    headers: { authorization: `Bearer ${user.token}` },
  });
  return r.json();
}

async function createEvent(pairId, id, user, fields) {
  const r = await fetch(
    `http://${fsHost}/v1/projects/${project}/databases/(default)/documents/pairs/${pairId}/events?documentId=${id}`,
    { method: "POST", headers: { "content-type": "application/json", authorization: `Bearer ${user.token}` },
      body: JSON.stringify({ fields }) },
  );
  return r.status;
}

const assert = (cond, msg) => { if (!cond) { console.error("FAIL:", msg); process.exit(1); } console.log("ok:", msg); };

const anya = await signUp();
const max = await signUp();
const { pairId, code } = await call("createPair", anya, { petName: "Мурка", species: "cat", myName: "Аня" });
assert(pairId && /^[A-Z2-9]{6}$/.test(code), `createPair вернул пару и код ${code}`);

try { await call("joinPair", anya, { code, myName: "Аня" }); assert(false, "свой код должен отклоняться"); }
catch (e) { assert(e.details?.reason === "own-code", "свой код → own-code"); }

await call("joinPair", max, { code: code.toLowerCase(), myName: "Макс" });
let pair = await getDoc(`pairs/${pairId}`, max);
assert(pair.fields.status.stringValue === "active", "joinPair: пара активна");
assert(pair.fields.visit.mapValue.fields.hostUid.stringValue === max.uid, "первый визит у Макса");

const eventId = "6F9619FF-8B86-D011-B42D-00C04FC964FF";
const status = await createEvent(pairId, eventId, anya, {
  type: { stringValue: "action" }, action: { stringValue: "missYou" },
  byUid: { stringValue: anya.uid }, clientAt: { timestampValue: new Date().toISOString() },
});
assert(status === 200, "правила пропускают событие участника");
const again = await createEvent(pairId, eventId, anya, {
  type: { stringValue: "action" }, action: { stringValue: "missYou" },
  byUid: { stringValue: anya.uid }, clientAt: { timestampValue: new Date().toISOString() },
});
assert(again === 409 || again === 403, `повтор того же id отклонён (${again})`);

for (let i = 0; i < 40; i++) {
  pair = await getDoc(`pairs/${pairId}`, anya);
  if (pair.fields.pet.mapValue.fields.lastEvent?.mapValue) break;
  await new Promise((r) => setTimeout(r, 250));
}
const last = pair.fields.pet.mapValue.fields.lastEvent?.mapValue?.fields;
assert(last?.action?.stringValue === "missYou" && last?.byUid?.stringValue === anya.uid, "триггер onEventCreated применил «Скучаю»");
assert(pair.fields.pet.mapValue.fields.missYouAt?.mapValue?.fields?.[anya.uid], "missYouAt записан");

await call("leavePair", max, {});
pair = await getDoc(`pairs/${pairId}`, anya);
assert(pair.fields.status.stringValue === "dissolved", "leavePair распустил пару");
console.log("E2E OK");
