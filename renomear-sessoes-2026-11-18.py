# Organiza as sessões do Claude Code (18/11/2026).
#   1. Renomeia 5 sessões cujo título não bate mais com o assunto (linha custom-title no fim do .jsonl).
#   2. Grupos: este chat do Unio vai para Parresia (os 5 ativos da Parresia no topo do grupo) e o de compras
#      para Pessoal. Os mesmos grupos passam a valer também quando o VS Code abre na pasta atas (lá não havia
#      grupo nenhum, só dois "New group" vazios). Todos recolhidos, como você pediu em 11/11.
#   3. Arquivadas: tira todas da lista de ocultas (hoje não há nenhuma; fica de garantia).
#
# FECHE O VS CODE antes e rode num terminal fora dele. Faz cópia do state.vscdb antes de gravar.
#   python C:\Users\olive\Projetos\manutencao-xps\renomear-sessoes-2026-11-18.py --simular   (só mostra)
#   python C:\Users\olive\Projetos\manutencao-xps\renomear-sessoes-2026-11-18.py             (aplica)
import json, os, shutil, sqlite3, subprocess, sys, time, uuid

POOL = os.path.expanduser(r"~\.claude\projects\C--Users-olive")
VSDB = os.path.join(os.environ["APPDATA"], r"Code\User\globalStorage\state.vscdb")
CHAVE = "Anthropic.claude-code"
ORIGEM = "sessionGroups:C:\\Users\\olive"                    # grupos organizados em 11/11
DESTINOS = [ORIGEM, "sessionGroups:c:\\Users\\olive\\Projetos\\atas"]

TITULOS = {
    "098e7720": "Unio · QA, retestes do Gustavo e canal de Feedback",
    "9746f500": "Central Parresia 01 · Koynus Desk e daily",
    "31f2a83f": "Colatina · QA do site (SUP-1235)",
    "a4e22eb5": "Faculdade · questões de prova (13/11)",
    "505ebbd2": "Compras · promoções de tecnologia (nov/2026)",
}
# grupo -> sessões que entram ou sobem para o topo, nesta ordem
TOPO = {
    "Parresia": ["098e7720", "e9c8eabc", "9746f500", "f6c0b658", "31f2a83f"],
    "Pessoal": ["505ebbd2"],
}


def vscode_aberto():
    r = subprocess.run(["tasklist", "/FI", "IMAGENAME eq Code.exe", "/NH"], capture_output=True, text=True)
    return "Code.exe" in r.stdout


def resolver(prefixo):
    achados = [f[:-6] for f in os.listdir(POOL) if f.startswith(prefixo) and f.endswith(".jsonl")]
    return achados[0] if len(achados) == 1 else None


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    simular = "--simular" in sys.argv
    if not simular and vscode_aberto():
        print("O VS Code está aberto. Feche todas as janelas dele e rode de novo (num terminal fora do VS Code).")
        return 1

    # 1. títulos
    for pref, titulo in TITULOS.items():
        sid = resolver(pref)
        if not sid: print(f"PULEI {pref}: não achei no pool"); continue
        if not simular:
            with open(os.path.join(POOL, sid + ".jsonl"), "a", encoding="utf-8") as f:
                f.write(json.dumps({"type": "custom-title", "customTitle": titulo, "sessionId": sid}, ensure_ascii=False) + "\n")
        print(f"1. título  {pref} -> {titulo}")

    # 2 e 3. estado do VS Code
    con = sqlite3.connect(f"file:{VSDB}?mode={'ro' if simular else 'rw'}", uri=True)
    estado = json.loads(con.execute("select value from ItemTable where key=?", (CHAVE,)).fetchone()[0])
    grupos = [g for g in estado.get(ORIGEM, []) if g.get("sessionIds")]
    if not grupos:
        print("Não achei os grupos de 11/11 em C:\\Users\\olive. Nada foi gravado."); return 1
    for nome, prefs in TOPO.items():
        ids = [s for s in (resolver(p) for p in prefs) if s]
        for g in grupos:                                       # tira de onde estiverem
            g["sessionIds"] = [s for s in g["sessionIds"] if s not in ids]
        alvo = next((g for g in grupos if g["name"] == nome), None)
        if alvo is None:
            alvo = {"id": str(uuid.uuid4()), "name": nome, "collapsed": True, "sessionIds": []}; grupos.append(alvo)
        alvo["sessionIds"] = ids + alvo["sessionIds"]
    for g in grupos: g["collapsed"] = True
    grupos = [g for g in grupos if g["sessionIds"]]
    for chave in DESTINOS:
        copia_grupos = [dict(g, id=(g["id"] if chave == ORIGEM else str(uuid.uuid4())), sessionIds=list(g["sessionIds"])) for g in grupos]
        estado[chave] = copia_grupos
    print("2. grupos (valem em C:\\Users\\olive e na pasta atas): " + " · ".join(f"{g['name']} ({len(g['sessionIds'])})" for g in grupos))
    print("   Parresia, no topo: " + ", ".join(TITULOS.get(p, p) if p in TITULOS else p for p in TOPO["Parresia"]))

    ocultas = estado.get("hiddenSessionIds", [])
    existem = {f[:-6] for f in os.listdir(POOL) if f.endswith(".jsonl")}
    desarquivar = [i for i in ocultas if i in existem]
    estado["hiddenSessionIds"] = []
    estado.setdefault("sessionUnarchivedAt", {}).update({i: int(time.time() * 1000) for i in desarquivar})
    print(f"3. arquivadas: {len(desarquivar)} desarquivadas ({len(ocultas) - len(desarquivar)} da lista já não existiam)")

    if simular:
        print("\nSimulação: nada foi gravado."); return 0
    copia = VSDB + f".antes-organizar-{time.strftime('%Y%m%d-%H%M%S')}"
    con.close(); shutil.copy2(VSDB, copia)
    con = sqlite3.connect(VSDB)
    con.execute("update ItemTable set value=? where key=?", (json.dumps(estado, ensure_ascii=False), CHAVE))
    con.commit(); con.close()
    print(f"\nPronto. Cópia do estado anterior: {copia}\nAbra o VS Code de novo.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
