"""Copia a organização das sessões do Claude Code (grupos, arquivadas, ocultas, filtro) de um VS Code
para o outro. Só mexe nas chaves de sessão; login, conta e experimentos de cada conta ficam como estão.

Uso: python sincronizar-sessoes-vscode.py <de: principal|conta2> [--aplicar]
Sem --aplicar só mostra o que mudaria. O VS Code de DESTINO precisa estar fechado (ele regrava o
banco ao sair e desfaria a cópia); o de origem pode estar aberto (leitura).

Grupos são JUNTADOS, não trocados: vale o grupo da origem, e a sessão que só o destino tinha agrupado
continua no grupo dela. Até 13/12/2026 a cópia era por cima e apagava o que tinha sido agrupado só no
destino (em 10/12 uma sessão perdeu o grupo assim).
"""

import json
import os
import shutil
import sqlite3
import sys
from datetime import datetime

BANCOS = {
    "principal": os.path.expandvars(r"%APPDATA%\Code\User\globalStorage\state.vscdb"),
    "conta2": os.path.expanduser(r"~\.vscode-conta2-data\User\globalStorage\state.vscdb"),
}
COPIAS = os.path.expanduser(r"~\.claude-sincronia\copias")
CHAVE = "Anthropic.claude-code"
PREFIXOS = ("sessionGroups:", "sessionSectionCollapseState:", "sessionUnread:")
SOLTAS = ("hiddenSessionIds", "sessionUnarchivedAt", "sessionListFilter", "collapsedPanelSections")


def juntar_grupos(da_origem: list, do_destino: list) -> list:
    """Grupos da origem, mais as sessões que só o destino tinha agrupado (no grupo de mesmo nome)."""
    saida = [dict(g, sessionIds=list(g.get("sessionIds", []))) for g in da_origem]
    ja = {s for g in saida for s in g["sessionIds"]}
    for g in do_destino or []:
        so_no_destino = [s for s in g.get("sessionIds", []) if s not in ja]
        if not so_no_destino:
            continue
        alvo = next((x for x in saida if x.get("name") == g.get("name")), None)
        if alvo is None:
            alvo = dict(g, sessionIds=[])
            saida.append(alvo)
        alvo["sessionIds"] += so_no_destino
    return saida


def ler(caminho: str) -> dict:
    con = sqlite3.connect(f"file:{caminho}?mode=ro", uri=True)
    linha = con.execute("select value from ItemTable where key=?", (CHAVE,)).fetchone()
    con.close()
    return json.loads(linha[0]) if linha else {}


def main() -> int:
    if len(sys.argv) < 2 or sys.argv[1] not in BANCOS:
        print(__doc__)
        return 2
    de = sys.argv[1]
    para = "conta2" if de == "principal" else "principal"
    aplicar = "--aplicar" in sys.argv
    origem, destino = ler(BANCOS[de]), ler(BANCOS[para])
    chaves = [k for k in origem if k.startswith(PREFIXOS) or k in SOLTAS]
    novo = {k: juntar_grupos(origem[k], destino.get(k)) if k.startswith("sessionGroups:") else origem[k] for k in chaves}
    mudam = [k for k in chaves if novo[k] != destino.get(k)]
    grupos = origem.get("sessionGroups:C:\\Users\\olive", [])
    print(f"sessões: {de} -> {para} · {len(mudam)} chave(s) diferente(s) · {len(grupos)} grupo(s) em ~")
    for k in mudam:
        print("  muda:", k)
        if k.startswith("sessionGroups:"):
            na_origem = {s for g in origem[k] for s in g.get("sessionIds", [])}
            mantidas = sum(1 for g in novo[k] for s in g["sessionIds"] if s not in na_origem)
            if mantidas:
                print(f"    {mantidas} sessão(ões) agrupada(s) só na {para}: mantida(s)")
    if not mudam or not aplicar:
        return 0 if not mudam else 1
    copia = os.path.join(COPIAS, f"state-{para}-{datetime.now():%Y%m%d-%H%M%S}.vscdb")
    os.makedirs(os.path.dirname(copia), exist_ok=True)
    shutil.copy2(BANCOS[para], copia)
    for k in chaves:
        destino[k] = novo[k]
    con = sqlite3.connect(BANCOS[para])
    con.execute("insert or replace into ItemTable(key, value) values (?, ?)", (CHAVE, json.dumps(destino)))
    con.commit()
    con.close()
    print(f"aplicado; cópia de segurança em {copia}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
