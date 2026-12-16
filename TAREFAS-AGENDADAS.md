# Tarefas agendadas do XPS (inventário)

Levantado em 01/11/2026 e conferido de novo em 15/12/2026 com `Get-ScheduledTask` e `Get-ScheduledTaskInfo`.
Atualize esta página sempre que criar, mudar ou apagar uma tarefa.

Para conferir de novo:

```powershell
Get-ScheduledTask -TaskPath '\' | ForEach-Object { $i = $_ | Get-ScheduledTaskInfo
  '{0,-40} {1,-8} última {2:dd/MM HH:mm} (0x{3:X})  próxima {4:dd/MM HH:mm}' -f $_.TaskName, $_.State, $i.LastRunTime, $i.LastTaskResult, $i.NextRunTime }
```

Pausar uma tarefa sem apagar: `Disable-ScheduledTask -TaskName '<nome>'` (volta com `Enable-ScheduledTask`).

## As do Pedro

Todas rodam escondidas (sem piscar janela) por um `rodar-escondido.vbs`, sem admin, como o usuário `olive`.

| Tarefa | O que faz | Quando roda | Dono (projeto) | Último resultado (01/11) | Desligar se... |
|---|---|---|---|---|---|
| `Hermes-Ciclo` | Lê o 99Freelas logado, avalia, precifica e prepara propostas. Nunca envia. | A cada 3 h, 08:00 a 20:00, até 10 min de atraso (medido em 15/12) | `~/Projetos/hermes` (`agendar/instalar-tarefas.ps1`) | 0x0 | o critério de corte bater (30/11/2026, 20 envios curtos sem fechamento) ou a conta do 99Freelas receber aviso. Pausa normal: botão Pausar no painel (cria `dados/PARAR`) |
| `Hermes-Vigia` | Confere respostas, aceites e o saldo de conexões, e avisa. | A cada 2 h, o dia todo | `~/Projetos/hermes` | 0x0 | o Hermes for desligado. Pausa: painel › Mais (cria `dados/PARAR-VIGIA`) |
| `Cosmos-Dados` | Commits, notas do Sinapse e propostas do Hermes do dia viram estrelas no papel de parede. | A cada 10 min | `~/Projetos/cosmos` (`agendar/`) | 0x0 | o papel de parede Cosmos sair do Lively, ou para economizar bateria fora da tomada |
| `Cosmos-Spotify` | Atualiza as capas do papel de parede pelo Spotify (mais ouvidos e recentes). Só leitura. | A cada 3 h | `~/Projetos/cosmos` | 0x0 | o Cosmos sair do ar ou o token do Spotify for revogado |
| `Instituto Automacao - Redacao do dia` 🔴 **PARADA em 26/11/2026** | Escreve, confere e publica as notícias do Instituto Automação. **Desligada** porque o banco do Instituto estourou o teto diário do D1 (6,9 milhões de linhas num dia) e derrubou junto o Retífica OS — o teto é por CONTA. Religar só depois do índice em `item(fonte_id)`: `instituto-automacao/docs/OTIMIZAR-D1.md`. Volta com `Enable-ScheduledTask -TaskName 'Instituto Automacao - Redacao do dia'`. | Todo dia 07:30 e 15:30 | `~/Projetos/_redacao-instituto` (`redacao-local.ps1`; regras em `docs/REDACAO.md` do Instituto) | 0x0 (falhou em 31/10 e na manhã de 01/11 com o notebook desligado) | o site do Instituto parar de publicar notícia, ou a redação mudar para um servidor |
| `QA-Radar-Diario` | Captura diária da série de QA da Parresia (`rotina.py daily`). Só leitura no ClickUp. | Seg a sex, 08:47 | `~/Projetos/qa-parresia` (trabalho) | 0x0 (30/10) | a série de QA deixar de ser usada. A memória diz "rotinas pausadas" desde 03/09, mas esta segue rodando: decidir |
| `Sinapse-Diario-Semanal` | Gera o resumo da semana do Sinapse (`01-DIARIO/semana-AAAA-Wnn.md`) de commits, atas e prazos, sem IA; commit e push só desse arquivo. | Domingo 21:00; no logon só se a de domingo falhou | `~/Projetos/sinapse` (`scripts/diario-semana.py`) | 0x0 | o diário semanal deixar de ser lido |
| `MicPin100` | Mantém o volume do microfone em 100% (impede o controle automático de Teams, Meet e Opera de baixar). | No logon | `%LOCALAPPDATA%\mic-pin` (memória "Mic sem processamento") | 0x0 | trocar de microfone ou o Windows ganhar um jeito nativo de travar o volume |
| `Cloudflare-Gasto-Diario` | Mede o gasto da conta Cloudflare contra as franquias dos 5 dólares e **só avisa quando há algo a olhar**: excedente projetado, ou alguma franquia passando de 50% até o fim do mês. Nos outros dias só escreve em `saida/cloudflare-gasto.log`. | Todo dia 09:10 (com até 5 min de atraso) | `~/Projetos/manutencao-xps` (`cloudflare-gasto.mjs` + `.ps1`) | 0x0 (26/11, criada) | a conta sair do Workers Paid, ou o gasto deixar de importar |
| `Instituto-Otimizar-D1` | Lembrete semanal de que a redação do Instituto está parada até o índice em `item(fonte_id)`. | Segunda 09:30 | `~/Projetos/instituto-automacao/docs/OTIMIZAR-D1.md` | 0x0 (26/11, criada) | **apagar quando o índice estiver aplicado e a redação religada** |
| `Atende-Vigia-WhiteLabel` (a instalar pelo Pedro: `qa-parresia/scripts/instalar-vigia-white-label.ps1`) | Lê o `/api/` público do teste e da produção do Koynus Atende e avisa (toast + painel da mestra) quando o nome da instalação deixar de ser "Chatwoot" (DESK-22). Só GET. | A cada 30 min, 08:00 a 20:00 | `~/Projetos/qa-parresia` (`scripts/vigiar-white-label.mjs`) | criada em 15/12 | o White Label for medido e o DESK-22 fechar (`-Remover`) |
| `Sinapse-Espelho-Claude` (a instalar pelo Pedro: `instalar-espelho-claude.ps1`) | Gera o espelho do harness do Claude no Sinapse (`10-CLAUDE/`: memórias filtradas, resumos de sessão, configurações, skills, scripts, tarefas) e faz commit só dessa pasta. Resumos novos pelo Haiku, no máximo 15 por rodada. | Todo dia 22:30 | `~/Projetos/sinapse` (`scripts/espelho-claude.py --commit`) | criada em 16/12 | o espelho deixar de ser lido |
| `Hermes-Vagas` | Radar de vagas remotas (Remote OK, Remotive, We Work Remotely) para a nota `hermes-vagas` do Sinapse. Nunca se candidata. | Todo dia 08:30 | `~/Projetos/hermes` | 0x0 (15/12) | o radar deixar de ser lido |
| `Hermes-LinkedIn` | Rascunho do post da semana no LinkedIn a partir das notas de projeto. Nunca publica sozinho. | Segunda 09:00 | `~/Projetos/hermes` | 0x0 (14/12) | os posts pararem |
| `Claude-Sincronizar-Contas` | Iguala as duas contas do Claude Code e os dois VS Code (`sincronizar-contas-claude.ps1 -Aplicar -Quieto`; o mais novo vence, com cópia de segurança). | No logon | `~/Projetos/manutencao-xps` | 0x0 (15/12) | deixar de usar a conta 2 |
| `Metis-Sincronizar` | Métis (financeiro do Sinapse): lê o banco pelo Open Finance (Meu Pluggy, só leitura), grava no razão do vault e faz commit só do razão. | Todo dia 17:00 | `~/Projetos/sinapse-app` (`scripts/financas/`) | 0x0 (14/12) | trocar de agregador ou de banco |
| `Sinapse-Lembrete-agua` | Lembrete de beber água. | Seg a sex, de hora em hora das 10:00 às 16:00 | `~/Projetos/sinapse-app` (`scripts/lembretes/`) | 0x0 (15/12) | o lembrete incomodar |
| `Thoth-Vigia-UNIPE` ⏸️ **desligada** (última execução 08/12) | Vigia da plataforma da UNIPE para a fila do Thoth (`fila/vigia-oculto.vbs`). | A cada 2 h a partir das 20:00 | `~/Projetos/thoth` | 0x0 (08/12) | (já desligada; religar com `Enable-ScheduledTask -TaskName 'Thoth-Vigia-UNIPE'`) |

`NoSQL-Desafio-GeoLog` foi apagada em 15/12/2026 (o script dela já não existia).

## De terceiros (instaladas por programas)

Ficam aqui só para saber o que é. Não são do Pedro.

| Tarefa | De quem | Quando | Observação |
|---|---|---|---|
| `Dell SupportAssistAgent AutoUpdate` | Dell | Sábado, 17:49 | último resultado 0x80070002 (arquivo não encontrado): o SupportAssist não está mais instalado. Apagar pede admin: `Unregister-ScheduledTask -TaskName 'Dell SupportAssistAgent AutoUpdate' -Confirm:$false` num PowerShell de administrador |
| `NVIDIA App SelfUpdate_{...}` | NVIDIA | Por evento | nunca rodou (0x41303) |
| `OneDrive Per-Machine Standalone Update Task` | Microsoft | Diário | nunca rodou (0x41303) em 15/12 |
| `OneDrive Reporting Task-<SID>` | Microsoft | Diário | |
| `OneDrive Startup Task-<SID>` | Microsoft | No logon | |
| `Opera GX scheduled Autoupdate ...` | Opera | Diário 09:02 e no logon | |
| `Opera GX scheduled assistant Autoupdate ...` | Opera | Diário 09:02 e no logon | |
| `\PowerToys\Autorun for olive` | Microsoft PowerToys | No logon | |
| `\SoftLanding\<SID>\SoftLandingCreativeManagementTask` | Windows (dicas e conteúdo) | Diário | |
| `PlatformExperiencesHelper_*` (3) | Microsoft Edge | No desbloqueio e outros eventos | |

## Duas cópias do `rodar-escondido.vbs`

Redação do Instituto, QA-Radar e Sinapse usam o `rodar-escondido.vbs` desta pasta (`esconder-janelas-tarefas.ps1`).
Hermes e Cosmos têm o seu, dentro de cada repositório (`agendar/rodar-escondido.vbs`). Mover ou apagar esta pasta
quebra as três primeiras.


## Cloudflare: os três níveis de aviso de gasto (26/11/2026)

O plano Workers Paid custa US$ 5 fixos e só passa disso quando o uso ultrapassa as franquias.
⚠️ **A Cloudflare não tem teto de gasto** — não existe botão de "não deixe passar de X". O que dá
é avisar cedo, em três camadas:

| Onde | O que vigia | Quando acende | Funciona com o PC desligado |
|---|---|---|---|
| Alerta de orçamento da Cloudflare | o gasto em dólares, a conta toda | passa de US$ 5,25 (acima dos 5 fixos, ou seja: excedente de verdade) | sim, e-mail |
| Alerta de uso da Cloudflare | pedidos do Workers | 7,5 milhões de 10 milhões | sim, e-mail |
| `Cloudflare-Gasto-Diario` | **tudo**: pedidos, CPU, D1 (linhas e tamanho), R2 (operações e tamanho) | excedente projetado, ou franquia passando de 50% | não |

A tarefa local existe porque a Cloudflare **só tem alerta de uso para `worker_requests`** — D1 e
R2 não têm, e foi justamente o D1 que derrubou tudo em 26/11.

⚠️ **O `.ps1` precisa de BOM (UTF-8 with BOM).** O Agendador chama por `powershell.exe` (5.1), que
lê arquivo sem BOM como ANSI; acento dentro de string quebra o parser e a tarefa devolve 0x1 sem
escrever uma linha de log. Os outros `.ps1` daqui passam sem BOM porque só usam acento em
comentário. E o `lembrete.ps1` **só roda no 5.1**: chamá-lo do pwsh 7 morre com
"Unable to find type ToastNotificationManager".
