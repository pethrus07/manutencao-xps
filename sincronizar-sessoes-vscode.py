"""Copia a organização das sessões do Claude Code (grupos, arquivadas, ocultas, filtro) de um VS Code
para o outro. Só mexe nas chaves de sessão; login, conta e experimentos de cada conta ficam como estão.

Uso: python sincronizar-sessoes-vscode.py <de: principal|conta2> [--aplicar]
Sem --aplicar só mostra o que mudaria. O VS Code de DESTINO precisa estar fechado (ele regrava o
banco ao sair e desfaria a cópia); o de origem pode estar aberto (leitura).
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
CHAVE = "Anthropic.claude-code"
PREFIXOS = ("sessionGroups:", "sessionSectionCollapseState:", "sessionUnread:")
SOLTAS = ("hiddenSessionIds", "sessionUnarchivedAt", "sessionListFilter", "collapsedPanelSections")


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
    mudam = [k for k in chaves if origem.get(k) != destino.get(k)]
    grupos = origem.get("sessionGroups:C:\\Users\\olive", [])
    print(f"sessões: {de} -> {para} · {len(mudam)} chave(s) diferente(s) · {len(grupos)} grupo(s) em ~")
    for k in mudam:
        print("  muda:", k)
    if not mudam or not aplicar:
        return 0 if not mudam else 1
    copia = os.path.expanduser(rf"~\.claude-sincronia\copias\state-{para}-{datetime.now():%Y%m%d-%H%M%S}.vscdb")
    os.makedirs(os.path.dirname(copia), exist_ok=True)
    shutil.copy2(BANCOS[para], copia)
    for k in chaves:
        destino[k] = origem[k]
    con = sqlite3.connect(BANCOS[para])
    con.execute("insert or replace into ItemTable(key, value) values (?, ?)", (CHAVE, json.dumps(destino)))
    con.commit()
    con.close()
    print(f"aplicado; cópia de segurança em {copia}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
