"""Escuta o registro que o instalador do Debian manda pela rede (UDP) e grava num arquivo.

Uso: python ouvir-syslog.py [porta] [arquivo]
O instalador so comeca a mandar depois de entrar no Wi-Fi.
"""
import datetime
import socket
import sys

porta = int(sys.argv[1]) if len(sys.argv) > 1 else 5514
arquivo = sys.argv[2] if len(sys.argv) > 2 else "instalador.syslog.txt"

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("0.0.0.0", porta))
print(f"ouvindo UDP {porta}, gravando em {arquivo}", flush=True)
with open(arquivo, "a", encoding="utf-8", errors="replace") as f:
    while True:
        dados, origem = s.recvfrom(65535)
        linha = dados.decode("utf-8", errors="replace").rstrip()
        f.write(f"{datetime.datetime.now():%H:%M:%S} {origem[0]} {linha}\n")
        f.flush()
