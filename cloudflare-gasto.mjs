/* ============================================================
   CLOUDFLARE · O GASTO DO MÊS CONTRA OS 5 DÓLARES

   O plano Workers Paid cobra US$ 5 fixos e só passa disso quando o uso
   ultrapassa as franquias. Então "não passar de 5" é a mesma pergunta que
   "o uso cabe na franquia?" — e é isso que se mede aqui, na conta real.

   ⚠️ A CLOUDFLARE NÃO TEM TETO DE GASTO. Não existe botão de "não deixe
   passar de X". O que dá para fazer é avisar cedo, e é o que este script e os
   dois alertas da conta fazem. Quem corta é a pessoa.

   Por que existe, além dos alertas nativos: a Cloudflare só tem alerta de uso
   para `worker_requests`. D1 e R2 não têm — e o D1 foi justamente quem
   derrubou tudo em 26/11/2026, estourando o teto DIÁRIO do plano grátis
   (5 milhões de linhas lidas) com 6,9 milhões num dia só, no banco do
   Instituto. A Retífica foi vítima: o teto é por CONTA, não por banco.

   Franquias conferidas em 26/11/2026 em developers.cloudflare.com/workers/
   platform/pricing e /r2/pricing. Se a Cloudflare mudar o preço, muda aqui.

   Rodar:  node cloudflare-gasto.mjs            (laudo na tela)
           node cloudflare-gasto.mjs --silencioso   (só o resumo de uma linha)
   Sai com código 1 quando há algo a olhar — é disso que o .ps1 faz o aviso.
   ============================================================ */
import { readFileSync, appendFileSync } from "node:fs";

const SILENCIOSO = process.argv.includes("--silencioso");
const CONTA = "642a4a3988033760c46abb97c122e0dd";
const EMAIL = "oliveiramichaelpedro@gmail.com";
const COFRE = "C:/Users/olive/Projetos/DU-SOL/cofre.md";
const LOG = "C:/Users/olive/Projetos/manutencao-xps/saida/cloudflare-gasto.log";

/* Aviso quando o PROJETADO do mês passa disto. 50% é cedo de propósito:
   dá semanas de antecedência em vez de horas. */
const ATENCAO = 50;

const chave = /Global API Key:\s*(\S+)/.exec(readFileSync(COFRE, "utf8"))?.[1];
if (!chave) { console.error("não achei a chave no cofre"); process.exit(2); }
const CAB = { "content-type": "application/json", "X-Auth-Email": EMAIL, "X-Auth-Key": chave };

const agora = new Date();
const inicio = new Date(Date.UTC(agora.getUTCFullYear(), agora.getUTCMonth(), 1));
const de = inicio.toISOString(), ate = agora.toISOString();
const corridos = Math.max((agora - inicio) / 86400000, 0.5);
const noMes = new Date(Date.UTC(agora.getUTCFullYear(), agora.getUTCMonth() + 1, 0)).getUTCDate();

const gql = async (query, variables) => {
  const r = await fetch("https://api.cloudflare.com/client/v4/graphql", {
    method: "POST", headers: CAB, body: JSON.stringify({ query, variables }) });
  const j = await r.json();
  if (j.errors?.length) throw new Error(JSON.stringify(j.errors).slice(0, 300));
  return j.data;
};
const n = x => Math.round(x).toLocaleString("pt-BR");

const itens = [];
const medir = (nome, usado, franquia, unidade, precoPorUnidadeExtra) => {
  const projetado = (usado / corridos) * noMes;
  const pct = (projetado / franquia) * 100;
  const custo = Math.max(0, projetado - franquia) * precoPorUnidadeExtra;
  itens.push({ nome, usado, franquia, unidade, projetado, pct, custo });
};

/* ---------- Workers ---------- */
const w = await gql(`query($c: String!, $de: Time!, $ate: Time!) {
  viewer { accounts(filter: { accountTag: $c }) {
    workersInvocationsAdaptive(limit: 10000, filter: { datetime_geq: $de, datetime_leq: $ate }) {
      sum { requests } quantiles { cpuTimeP50 } dimensions { scriptName } } } } }`,
  { c: CONTA, de, ate });
const inv = w.viewer.accounts[0].workersInvocationsAdaptive ?? [];
let pedidos = 0, cpuMs = 0;
for (const i of inv) { pedidos += i.sum.requests; cpuMs += (i.sum.requests * (i.quantiles?.cpuTimeP50 ?? 0)) / 1000; }
medir("Workers · pedidos", pedidos, 10_000_000, "pedidos", 0.30 / 1e6);
medir("Workers · tempo de CPU", cpuMs, 30_000_000, "ms", 0.02 / 1e6);

/* ---------- D1 ---------- */
const d = await gql(`query($c: String!, $de: Date!, $ate: Date!) {
  viewer { accounts(filter: { accountTag: $c }) {
    d1AnalyticsAdaptiveGroups(limit: 10000, filter: { date_geq: $de, date_leq: $ate }) {
      sum { rowsRead rowsWritten } dimensions { date databaseId } } } } }`,
  { c: CONTA, de: de.slice(0, 10), ate: ate.slice(0, 10) });
const grupos = d.viewer.accounts[0].d1AnalyticsAdaptiveGroups ?? [];
let lidas = 0, escritas = 0;
const porDia = new Map(), porBanco = new Map();
for (const x of grupos) {
  lidas += x.sum.rowsRead; escritas += x.sum.rowsWritten;
  porDia.set(x.dimensions.date, (porDia.get(x.dimensions.date) || 0) + x.sum.rowsRead);
  porBanco.set(x.dimensions.databaseId, (porBanco.get(x.dimensions.databaseId) || 0) + x.sum.rowsRead);
}
medir("D1 · linhas lidas", lidas, 25_000_000_000, "linhas", 0.001 / 1e6);
medir("D1 · linhas escritas", escritas, 50_000_000, "linhas", 1.0 / 1e6);

const bancos = await (await fetch(`https://api.cloudflare.com/client/v4/accounts/${CONTA}/d1/database`, { headers: CAB })).json();
const nomeBanco = new Map((bancos.result ?? []).map(b => [b.uuid, b.name]));
let gbD1 = 0;
for (const b of bancos.result ?? []) {
  const det = await (await fetch(`https://api.cloudflare.com/client/v4/accounts/${CONTA}/d1/database/${b.uuid}`, { headers: CAB })).json();
  gbD1 += (det.result?.file_size ?? 0) / 1e9;
}
medir("D1 · armazenamento", gbD1, 5, "GB", 0.75);

/* ---------- R2 ---------- */
const r2 = await gql(`query($c: String!, $de: Datetime!, $ate: Datetime!) {
  viewer { accounts(filter: { accountTag: $c }) {
    r2OperationsAdaptiveGroups(limit: 10000, filter: { datetime_geq: $de, datetime_leq: $ate }) {
      sum { requests } dimensions { actionType } } } } }`, { c: CONTA, de, ate });
const CLASSE_A = new Set(["PutObject", "CopyObject", "ListObjects", "ListBuckets", "CreateBucket",
  "CompleteMultipartUpload", "CreateMultipartUpload", "UploadPart", "UploadPartCopy",
  "PutBucketEncryption", "PutBucketCors", "PutBucketLifecycleConfiguration", "ListMultipartUploads", "ListParts"]);
let ca = 0, cb = 0;
for (const o of r2.viewer.accounts[0].r2OperationsAdaptiveGroups ?? [])
  (CLASSE_A.has(o.dimensions.actionType) ? (ca += o.sum.requests) : (cb += o.sum.requests));
medir("R2 · operações classe A", ca, 1_000_000, "ops", 4.50 / 1e6);
medir("R2 · operações classe B", cb, 10_000_000, "ops", 0.36 / 1e6);

const arm = await gql(`query($c: String!, $de: Datetime!, $ate: Datetime!) {
  viewer { accounts(filter: { accountTag: $c }) {
    r2StorageAdaptiveGroups(limit: 1000, filter: { datetime_geq: $de, datetime_leq: $ate }) {
      max { payloadSize metadataSize } dimensions { bucketName } } } } }`, { c: CONTA, de, ate });
let gbR2 = 0;
for (const b of arm.viewer.accounts[0].r2StorageAdaptiveGroups ?? [])
  gbR2 += ((b.max.payloadSize ?? 0) + (b.max.metadataSize ?? 0)) / 1e9;
/* ⚠️ armazenamento não se projeta pela média do mês: ele é um NÍVEL, não um
   acumulado. O que vale é o que está lá hoje. */
itens.push({ nome: "R2 · armazenamento", usado: gbR2, franquia: 10, unidade: "GB",
             projetado: gbR2, pct: (gbR2 / 10) * 100, custo: Math.max(0, gbR2 - 10) * 0.015 });

/* ---------- o laudo ---------- */
const extra = itens.reduce((s, x) => s + x.custo, 0);
const piores = [...itens].sort((a, b) => b.pct - a.pct);
const preocupa = piores.filter(x => x.pct >= ATENCAO);

if (!SILENCIOSO) {
  console.log(`\n══ CLOUDFLARE · ${ate.slice(0, 7)} · dia ${Math.floor(corridos)} de ${noMes} ══\n`);
  for (const x of piores) {
    const sinal = x.pct >= 90 ? "⛔" : x.pct >= ATENCAO ? "⚠️ " : "ok";
    console.log(`  ${sinal} ${x.nome.padEnd(26)} ${n(x.usado).padStart(14)} de ${n(x.franquia).padStart(14)} ${x.unidade.padEnd(8)}`
      + ` · projeta ${x.pct.toFixed(2)}% do mês` + (x.custo > 0.005 ? `  ⛔ US$ ${x.custo.toFixed(2)}` : ""));
  }
  const top = [...porBanco].sort((a, b) => b[1] - a[1]).slice(0, 3);
  console.log(`\n  quem mais lê no D1: ${top.map(([id, v]) => `${nomeBanco.get(id) || id.slice(0, 8)} ${n(v)}`).join(" · ")}`);
  const pico = [...porDia].sort((a, b) => b[1] - a[1])[0];
  if (pico) console.log(`  pior dia do mês: ${pico[0]} com ${n(pico[1])} linhas lidas`);
  console.log(`\n  mensalidade US$ 5,00 + excedente projetado US$ ${extra.toFixed(2)} = US$ ${(5 + extra).toFixed(2)}`);
}

const resumo = `${ate.slice(0, 10)}  total projetado US$ ${(5 + extra).toFixed(2)}`
  + `  ·  maior franquia usada: ${piores[0].nome} ${piores[0].pct.toFixed(1)}%`;
console.log(resumo);
try { appendFileSync(LOG, resumo + "\n"); } catch { /* sem pasta de saída, segue */ }

if (extra > 0.005) { console.log(`ALERTA: vai passar dos 5 dólares em US$ ${extra.toFixed(2)}`); process.exit(1); }
if (preocupa.length) { console.log(`ALERTA: ${preocupa.map(x => `${x.nome} em ${x.pct.toFixed(0)}%`).join("; ")}`); process.exit(1); }
process.exit(0);
