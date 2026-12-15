# faxina-claude.py — confere se a memória, as duas contas, as sessões e o vault estão batendo.
# Só LÊ: não apaga, não junta e não sincroniza nada. O conserto é do comando /faxina (ou seu, à mão).
#
#   python faxina-claude.py            relatório completo
#   python faxina-claude.py --rapido   pula a leitura dos transcritos (títulos das sessões)
#
# Sai com código 1 se houver alguma PENDÊNCIA (linha que começa com "!!"). Linha com "··" é só aviso.
#
# O que confere
#   1. Memória   índice x arquivos, cabeçalho, tamanho do índice, sobras na pasta, links e caminhos mortos
#   2. Contas    o que tem de ser junção continua junção; settings iguais; pasta home confiada; extensão
#   3. Sessões   título próprio, grupo, arquivadas e diferença entre as duas contas
#   4. Vault     mudança sem commit, commit sem push, índice de sessões atrasado
import hashlib, json, os, re, sqlite3, subprocess, sys, time

CASA = os.path.expanduser("~")
PRINCIPAL = os.path.join(CASA, ".claude")
CONTA2 = os.path.join(CASA, ".claude-conta2")
POOL = os.path.join(PRINCIPAL, "projects", "C--Users-olive")
MEM = os.path.join(POOL, "memory")
VAULT = os.path.join(CASA, "Projetos", "sinapse")
BANCOS = {
    "principal": os.path.expandvars(r"%APPDATA%\Code\User\globalStorage\state.vscdb"),
    "conta2": os.path.join(CASA, r".vscode-conta2-data\User\globalStorage\state.vscdb"),
}
ALVO_LINHAS, TETO_LINHAS = 140, 200       # o índice é cortado na leitura depois de 200 linhas
GRANDE_KB, VELHA_DIAS = 40, 120
EXEMPLOS = {"x", "path", "wikilinks", "...", "nome-de-memoria", "alvo", "grupo", "name"}  # [[x]] usado como exemplo
pendencias = []


def titulo(t):
    print(f"\n== {t}")


def ok(t):
    print(f"   ok  {t}")


def aviso(t):
    print(f"   ··  {t}")


def pendencia(t):
    print(f"   !!  {t}")
    pendencias.append(t)


def e_juncao(caminho):
    try:
        return bool(os.lstat(caminho).st_file_attributes & 0x400)  # FILE_ATTRIBUTE_REPARSE_POINT
    except OSError:
        return False


def memoria():
    titulo("1. Memória")
    indice = open(os.path.join(MEM, "MEMORY.md"), encoding="utf-8").read().splitlines()
    entradas = {}
    for l in indice:
        m = re.match(r"- \[(.*?)\]\((.*?)\)", l)
        if m:
            entradas[m.group(2)] = m.group(1)
        elif l.startswith("- "):
            pendencia(f"linha do índice fora do formato: {l[:70]}")
    arquivos = sorted(f for f in os.listdir(MEM) if f.endswith(".md") and f != "MEMORY.md")
    sobras = sorted(f for f in os.listdir(MEM) if not f.endswith(".md"))
    n = len(indice)
    if n >= TETO_LINHAS:
        pendencia(f"índice com {n} linhas: passou do teto de {TETO_LINHAS}, o fim não é lido")
    elif n >= ALVO_LINHAS:
        pendencia(f"índice com {n} linhas: acima do alvo de {ALVO_LINHAS} (juntar memórias do mesmo assunto)")
    else:
        ok(f"índice com {n} linhas ({len(entradas)} entradas; alvo abaixo de {ALVO_LINHAS})")
    sem_arquivo = [f for f in entradas if f not in arquivos]
    sem_linha = [f for f in arquivos if f not in entradas]
    if sem_arquivo:
        pendencia(f"linha do índice sem arquivo: {sem_arquivo}")
    if sem_linha:
        pendencia(f"arquivo sem linha no índice: {sem_linha}")
    if not sem_arquivo and not sem_linha:
        ok(f"{len(arquivos)} arquivos, todos no índice e nenhuma linha solta")
    if sobras:
        pendencia(f"sobras na pasta (não são memória): {sobras}")
    nomes = {f[:-3] for f in arquivos}
    # [[x]] que é nota do vault é link válido (memória pode apontar para o Sinapse)
    notas_vault = {os.path.splitext(n)[0] for _, _, fs in os.walk(VAULT) for n in fs if n.endswith(".md")} if os.path.isdir(VAULT) else set()
    ruins, mortos, caminhos, grandes, velhas = [], set(), {}, [], []
    agora = time.time()
    for f in arquivos:
        p = os.path.join(MEM, f)
        tx = open(p, encoding="utf-8", errors="replace").read()
        fm = re.match(r"---\r?\n(.*?)\r?\n---", tx, re.S)
        if not fm:
            ruins.append(f"{f} (sem cabeçalho)")
        else:
            nome = re.search(r"^name:\s*(.+)$", fm.group(1), re.M)
            if not nome or nome.group(1).strip().strip('"') != f[:-3]:
                ruins.append(f"{f} (name diferente do arquivo)")
            if not re.search(r"^description:\s*\S", fm.group(1), re.M):
                ruins.append(f"{f} (sem description)")
            if not re.search(r"^\s*type:\s*(user|feedback|project|reference)\b", fm.group(1), re.M):
                ruins.append(f"{f} (type ausente ou desconhecido)")
        mortos |= {(f, l.strip()) for l in re.findall(r"\[\[([^\]|#]+)", tx) if l.strip() not in nomes | notas_vault and l.strip() not in EXEMPLOS}
        for m in re.finditer(r"`((?:~[\\/]|[Cc]:\\Users\\olive\\)[^`\n]+)`", tx):
            # caminho já anotado como morto ("não existe mais", "nos servidores") não é pendência
            if re.search(r"não existem? mais|nos servidores|ainda não cri", tx[m.end():m.end() + 200]):
                continue
            c = m.group(1).strip().rstrip(".,;:")
            if any(x in c for x in "<>*|…$%{") or "..." in c or " " in c.strip("\\/"):
                continue
            real = os.path.expanduser(c.replace("/", "\\")) if c.startswith("~") else c
            if not os.path.exists(real):
                caminhos.setdefault(f, []).append(c)
        if len(tx.encode("utf-8")) > GRANDE_KB * 1024:
            grandes.append(f"{f[:-3]} ({len(tx.encode('utf-8')) // 1024} KB)")
        if (agora - os.path.getmtime(p)) / 86400 > VELHA_DIAS:
            velhas.append(f[:-3])
    if ruins:
        pendencia(f"cabeçalho com problema: {ruins}")
    else:
        ok("cabeçalho (name, description, type) certo em todos")
    if mortos:
        aviso(f"{len(mortos)} link(s) [[x]] sem memória com esse nome (assunto ainda não escrito ou nome antigo):")
        for f, l in sorted(mortos)[:12]:
            print(f"         {f[:-3]} -> [[{l}]]")
    if caminhos:
        total = sum(len(v) for v in caminhos.values())
        aviso(f"{total} caminho(s) citado(s) que não existem mais no disco, em {len(caminhos)} memória(s):")
        for f, cs in sorted(caminhos.items())[:15]:
            print(f"         {f[:-3]}: {', '.join(sorted(set(cs))[:3])}")
    if grandes:
        aviso(f"memórias acima de {GRANDE_KB} KB (candidatas a enxugar): {', '.join(grandes)}")
    if velhas:
        aviso(f"{len(velhas)} memória(s) sem mexer há mais de {VELHA_DIAS} dias (conferir se ainda valem): {', '.join(velhas[:10])}{'…' if len(velhas) > 10 else ''}")


def contas():
    titulo("2. Contas (principal e conta 2)")
    for nome in ("skills", "hooks", "file-history", os.path.join("projects", "C--Users-olive")):
        p = os.path.join(CONTA2, nome)
        if e_juncao(p) and os.path.samefile(p, os.path.join(PRINCIPAL, nome)):
            ok(f"{nome}: mesma pasta nas duas contas (junção)")
        elif os.path.exists(p):
            pendencia(f"{nome} da conta 2 virou pasta separada: as contas vão divergir (rodar sincronizar-tudo.ps1 -De principal)")
        else:
            pendencia(f"{nome} não existe na conta 2")
    soltos = [d for d in os.listdir(os.path.join(CONTA2, "projects"))
              if not e_juncao(os.path.join(CONTA2, "projects", d)) and "-AppData-Local-Temp-" not in d and d != "C--WINDOWS-system32"]
    if soltos:
        pendencia(f"pasta(s) de projeto só da conta 2, fora do histórico comum: {soltos[:6]}")
    reais = [d for d in os.listdir(os.path.join(PRINCIPAL, "projects"))
             if not e_juncao(os.path.join(PRINCIPAL, "projects", d)) and "-AppData-Local-Temp-" not in d and d != "C--Users-olive"]
    if reais:
        aviso(f"pasta(s) de projeto com histórico próprio na principal (fora do pool único): {reais[:6]}")
    pares = {
        "settings.json do Claude": (os.path.join(PRINCIPAL, "settings.json"), os.path.join(CONTA2, "settings.json")),
        "settings.json do VS Code": (os.path.expandvars(r"%APPDATA%\Code\User\settings.json"), os.path.join(CASA, r".vscode-conta2-data\User\settings.json")),
    }
    for nome, (a, b) in pares.items():
        try:
            iguais = hashlib.sha256(open(a, "rb").read()).digest() == hashlib.sha256(open(b, "rb").read()).digest()
        except OSError as e:
            pendencia(f"{nome}: não consegui ler ({e.filename})")
            continue
        (ok if iguais else pendencia)(f"{nome}: {'igual nas duas' if iguais else 'DIFERENTE entre as contas (sincronizar-tudo.ps1 resolve)'}")
    for conta, arq in (("principal", os.path.join(CASA, ".claude.json")), ("conta 2", os.path.join(CONTA2, ".claude.json"))):
        try:
            projetos = json.load(open(arq, encoding="utf-8")).get("projects", {})
        except (OSError, ValueError):
            pendencia(f"{conta}: não consegui ler o .claude.json")
            continue
        casa = next((v for k, v in projetos.items() if k.replace("\\", "/").rstrip("/").lower() == CASA.replace("\\", "/").lower()), {})
        (ok if casa.get("hasTrustDialogAccepted") else pendencia)(
            f"{conta}: pasta home {'confiada (sem aviso ao abrir)' if casa.get('hasTrustDialogAccepted') else 'NÃO confiada: o aviso de confiança volta a cada sessão'}")
    try:
        ext = next(e for e in json.load(open(os.path.join(CASA, r".vscode\extensions\extensions.json"), encoding="utf-8")) if e["identifier"]["id"] == "anthropic.claude-code")
        fixa = ext.get("metadata", {}).get("pinned")
        ok(f"extensão do Claude Code {ext['version']}" + (" (fixada: não atualiza sozinha)" if fixa else " (atualiza sozinha)"))
    except (OSError, ValueError, StopIteration, KeyError):
        aviso("não achei a extensão do Claude Code no VS Code")
    try:
        v = subprocess.run(["claude", "--version"], capture_output=True, text=True, timeout=30, shell=True).stdout.strip()
        ok(f"claude do terminal: {v}")
    except Exception:
        aviso("não consegui rodar `claude --version`")


def estado(caminho):
    con = sqlite3.connect(f"file:{caminho}?mode=ro", uri=True)
    linha = con.execute("select value from ItemTable where key=?", ("Anthropic.claude-code",)).fetchone()
    con.close()
    return json.loads(linha[0]) if linha else {}


def tem_titulo(arq):
    with open(arq, "rb") as f:
        resto = b""
        while True:
            pedaco = f.read(4 << 20)
            if not pedaco:
                return False
            if b'"type":"custom-title"' in resto + pedaco or b'"type": "custom-title"' in resto + pedaco:
                return True
            resto = pedaco[-64:]


def sessoes(rapido):
    titulo("3. Sessões")
    ids = {f[:-6]: os.path.join(POOL, f) for f in os.listdir(POOL) if f.endswith(".jsonl")}
    try:
        est = {c: estado(b) for c, b in BANCOS.items()}
    except sqlite3.Error as e:
        pendencia(f"não consegui ler o estado do VS Code: {e}")
        return
    chave = "sessionGroups:C:\\Users\\olive"
    for conta, e in est.items():
        grupos = e.get(chave, [])
        agrupadas = {s for g in grupos for s in g.get("sessionIds", [])}
        soltas = sorted(set(ids) - agrupadas)
        vazios = [g.get("name") for g in grupos if not g.get("sessionIds")]
        abertos = [g.get("name") for g in grupos if g.get("sessionIds") and not g.get("collapsed")]
        ocultas = [s for s in e.get("hiddenSessionIds", []) if s in ids]
        resumo = " · ".join(f"{g.get('name')} ({len(g.get('sessionIds', []))})" for g in grupos if g.get("sessionIds"))
        print(f"       {conta}: {resumo}")
        (pendencia if soltas else ok)(f"{conta}: {len(soltas)} sessão(ões) fora de grupo" + (f" -> {[s[:8] for s in soltas]}" if soltas else ""))
        if vazios:
            pendencia(f"{conta}: grupo(s) vazio(s): {vazios}")
        if abertos:
            aviso(f"{conta}: grupo(s) aberto(s) (o combinado é tudo recolhido): {abertos}")
        if ocultas:
            aviso(f"{conta}: {len(ocultas)} sessão(ões) arquivada(s): {[s[:8] for s in ocultas]}")
    de_sessao = lambda e: {k: v for k, v in e.items() if k.startswith(("sessionGroups:", "sessionSectionCollapseState:", "sessionUnread:")) or k in ("hiddenSessionIds", "sessionListFilter", "collapsedPanelSections")}
    a, b = de_sessao(est["principal"]), de_sessao(est["conta2"])
    difere = sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k))
    (pendencia if difere else ok)("organização das sessões " + (f"DIFERENTE entre as contas em: {difere}" if difere else "igual nas duas contas"))
    if rapido:
        aviso("títulos não conferidos (--rapido)")
        return
    sem = sorted(s for s, arq in ids.items() if not tem_titulo(arq))
    (pendencia if sem else ok)(f"{len(ids)} sessões no pool; {len(sem)} sem título próprio" + (f" -> {[s[:8] for s in sem]}" if sem else ""))


def vault():
    titulo("4. Vault (Sinapse)")
    if not os.path.isdir(os.path.join(VAULT, ".git")):
        pendencia(f"não achei o vault em {VAULT}")
        return
    git = lambda *a: subprocess.run(["git", "-C", VAULT, *a], capture_output=True, text=True, encoding="utf-8", errors="replace").stdout
    sujo = [l for l in git("status", "--porcelain").splitlines() if l.strip()]
    (aviso if sujo else ok)(f"{len(sujo)} arquivo(s) com mudança sem commit" + (": " + ", ".join(l[3:] for l in sujo[:6]) + ("…" if len(sujo) > 6 else "") if sujo else ""))
    frente = git("rev-list", "--count", "@{u}..HEAD").strip()
    (pendencia if frente not in ("", "0") else ok)(f"commits sem push: {frente or '0'}")
    moc = os.path.join(VAULT, "99-MOCS", "MOC-sessoes-claude.md")
    if os.path.exists(moc):
        tx = open(moc, encoding="utf-8").read()
        fora = [f[:8] for f in os.listdir(POOL) if f.endswith(".jsonl") and f[:8] not in tx]
        idade = int((time.time() - os.path.getmtime(moc)) / 86400)
        (pendencia if len(fora) > 10 else aviso if fora else ok)(f"índice de sessões do vault (mexido há {idade} dias): {len(fora)} sessão(ões) do pool não aparecem nele")
    else:
        aviso("o vault não tem 99-MOCS/MOC-sessoes-claude.md")
    nota = os.path.join(VAULT, "07-FONTES", "claude-code-duas-contas.md")
    if os.path.exists(nota):
        atras = os.path.getmtime(os.path.join(MEM, "claude-code-duas-contas.md")) - os.path.getmtime(nota)
        (aviso if atras > 86400 else ok)("nota das duas contas no vault " + (f"está {int(atras / 86400)} dia(s) atrás da memória" if atras > 86400 else "em dia com a memória"))


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    print(f"Faxina do Claude · {time.strftime('%d/%m/%Y %H:%M')} · só leitura")
    memoria()
    contas()
    sessoes("--rapido" in sys.argv)
    vault()
    print(f"\n{len(pendencias)} pendência(s)." if pendencias else "\nTudo batendo: nenhuma pendência.")
    return 1 if pendencias else 0


if __name__ == "__main__":
    sys.exit(main())
