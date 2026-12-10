# Como alterar o calendário de avaliações do SCRS

Este guia explica como registrar uma mudança no calendário 2027-2032 (mudar uma avaliação de ano, incluir, excluir ou trocar o tipo de trabalho) para que ela apareça no painel e fique rastreável: quem pediu, quando e por quê. Versão em inglês: `docs/how_to_change_the_calendar.md`.

## O princípio

| Arquivo | Papel | Quem edita |
|---|---|---|
| `data/assessment_schedule_v1.xlsx` | Planilha base. Versão de referência do calendário. | Ninguém. O código nunca a altera. |
| `data/calendar_changes.csv` | Log de mudanças. Uma linha por mudança, aplicadas em ordem sobre a base. | Você, à mão ou com `propose_changes.R`. |
| `output/assessment_schedule_tracked.xlsx` | O calendário atual (base + todas as mudanças), com cada mudança marcada e comentada. | Ninguém. É refeito pelo `run.R`. |
| `output/SCRS_assessment_calendar_dashboard.html` | O painel. | Ninguém. É refeito pelo `run.R`. |

Cada mudança fica, portanto, em três lugares: uma linha no log (com id, data, motivo e autor), uma célula marcada na planilha rastreada e um commit no histórico do git.

## Antes de começar

- R 4.3 ou mais recente, com `install.packages(c("openxlsx", "jsonlite", "testthat"))` feito uma vez.
- Abra um terminal na pasta do projeto (ou abra `scrs-calendar.Rproj` no RStudio).
- Confira que o projeto roda: `Rscript run.R`.

## Opção A: escrever a mudança no log (uma a três mudanças)

### A1. Acrescentar uma linha em `data/calendar_changes.csv`

Abra o arquivo no RStudio ou num editor de texto. Se usar o Excel, salve como **CSV UTF-8 (delimitado por vírgulas)**; o Excel em português costuma salvar com ponto e vírgula, e o código rejeita.

Colunas:

| Coluna | Conteúdo |
|---|---|
| `change_id` | Próximo id livre: `C006`, `C007`, ... Uma decisão que afeta vários estoques pode usar o mesmo número com sufixo do estoque (`C006-BSH-N`, `C006-BSH-S`). Os ids não podem se repetir. |
| `date` | Data da decisão, por exemplo `2027-03-15`. |
| `action` | `move`, `add`, `remove` ou `recode` (ver abaixo). |
| `stock` | Código do estoque exatamente como em `data/stocks.csv` (por exemplo `SWO-MED`). |
| `from_year`, `from_code` | A entrada como está hoje (para move, remove, recode). |
| `to_year`, `to_code` | A entrada como deve ficar (para move, add, recode). |
| `reason` | Por quê. Entre aspas duplas se tiver vírgula. |
| `requested_by` | Quem pediu. |
| `rec_defined` | `TRUE` se o novo ano é fixado por Recomendação ou pedido da Comissão (célula amarela, ◆ no painel), `FALSE` para tirar essa marca, em branco para manter como está. |

As quatro ações, com exemplos:

```csv
change_id,date,action,stock,from_year,from_code,to_year,to_code,reason,requested_by,rec_defined
C006,2027-03-15,move,SMT,2028,SA,2032,,"Assess with the other 2032 groups.",L.G. Cardoso,
C007,2027-03-15,add,POR-NW,,,2030,SA DL,"Joint data-limited assessment with NAFO.",Sharks SG,
C008,2027-03-15,remove,SFA-W,2028,SA,,,"Postponed; no new indices.",Billfish SG,
C009,2027-03-15,recode,BUM,2030,SA,,SA upd,"Update instead of a full assessment.",Billfish SG,
```

- **move**: muda o ano. Com `to_code` em branco, mantém o código. Para trocar só o código no mesmo ano, use recode.
- **add**: cria uma entrada. `from_year` e `from_code` ficam em branco.
- **remove**: exclui uma entrada. `to_year` e `to_code` ficam em branco.
- **recode**: troca o código no mesmo ano (`to_year` em branco). Com o mesmo código e só `rec_defined` preenchido, muda apenas a marca amarela.

Códigos aceitos em `to_code`: `SA` (avaliação completa), `SA upd` (update), `MSE stck` (status check sob um MP), `SA DL` (data-limited), `MP adoption`, `MP rev` (revisão do MP), `MP iter` (rodada do MP), `OM rec` (recondicionamento dos modelos operacionais), `data review`. Para criar um código novo, acrescente uma linha em `data/codes.csv`.

Os motivos (`reason`) ficam no idioma em que você escrever; como o material vai para o SCRS, o inglês é o mais prático.

### A2. Atualizar os textos, se necessário

O código não reescreve as explicações. Se a mudança altera o motivo do ano de avaliação de um estoque, edite `timing_status` e `timing_basis` em `data/stocks.csv`. Valores possíveis de `timing_status`: `Recommendation`, `2026 Commission`, `Depends on TAC decision`, `SCRS proposal`, `2027 meeting calendar`, `Conflicts with Recommendation`, `After the TAC period`, `No plan yet`. Se a mudança abre, resolve ou altera um ponto em aberto, edite `data/open_issues.csv`.

### A3. Regerar e conferir

```sh
Rscript run.R
```

O resumo mostra o número de linhas no log, de avaliações de estoque planejadas e de tarefas de MSE. Depois:

- abra `output/SCRS_assessment_calendar_dashboard.html` e confira as colunas dos anos;
- abra `output/assessment_schedule_tracked.xlsx`: a célula nova tem borda vermelha e texto em negrito vermelho, a célula que perdeu a entrada fica rosa, e as duas têm um comentário com id, data e motivo; a aba `Changes` lista o log inteiro.

### A4. Rodar os testes e fazer o commit

```sh
Rscript -e 'testthat::test_dir("tests/testthat")'
git add data/calendar_changes.csv data/stocks.csv data/open_issues.csv
git commit -m "C006: SMT 2028 -> 2032"
```

## Opção B: editar no Excel e deixar o script escrever as linhas do log

Use quando várias células mudam de uma vez, ou quando quem propõe a mudança prefere trabalhar na planilha.

### B1. Fazer uma cópia editável do calendário atual

Rode `Rscript run.R` e copie `output/assessment_schedule_tracked.xlsx` para uma pasta de trabalho fora de `data/` e `output/` (por exemplo `proposals/2027-03_billfish.xlsx`). Essa cópia já tem todas as mudanças feitas até agora, então você edita o calendário como ele está hoje.

### B2. Editar as células

No bloco do calendário (aba 1, uma linha por estoque, uma coluna por ano):

- escreva o código na célula do novo ano (`SA`, `SA upd`, `MSE stck`, ...); vários códigos numa célula são separados por `/`;
- apague a célula que a entrada deixou;
- para marcar um ano como fixado por Recomendação, pinte a célula de amarelo puro (`#FFFF00`); outros tons de amarelo não são reconhecidos;
- não renomeie estoques, não mova linhas ou colunas e não altere os cabeçalhos.

As bordas vermelhas, os preenchimentos rosa e os comentários de mudanças anteriores podem ficar; não atrapalham. Salve como .xlsx.

### B3. Gerar as linhas do log

```sh
Rscript propose_changes.R proposals/2027-03_billfish.xlsx
```

O script compara a cópia com o calendário atual (base + log), mostra as diferenças como linhas do log com os próximos ids livres, confere que aplicá-las reproduz exatamente a sua edição e grava as linhas em `output/proposed_changes.csv`.

Depois, uma de duas:

- abra `output/proposed_changes.csv`, preencha `reason` e `requested_by` e cole as linhas (sem o cabeçalho) no fim de `data/calendar_changes.csv`; ou
- acrescente direto, com um mesmo motivo para todas as linhas:

```sh
Rscript propose_changes.R proposals/2027-03_billfish.xlsx --by "Billfish SG" --reason "Agreed at the 2027 intersessional meeting" --append
```

Como o script interpreta as diferenças: uma entrada que some de um ano e aparece em outro com o mesmo código vira **move**; uma célula cuja única entrada troca de código vira **recode**; o resto vira **add** ou **remove**. Revise as linhas antes do commit: se, por exemplo, eram duas decisões diferentes, separe os ids ou os motivos à mão.

A marca condicional `*` (trabalho que depende de uma decisão da Comissão) não pode ser registrada no log. Se você a alterar, o script avisa; esse tipo de mudança exige uma nova planilha base (Opção C).

### B4. Seguir como na Opção A

Atualize `stocks.csv` / `open_issues.csv` se preciso (A2), rode `Rscript run.R` (A3), rode os testes e faça o commit (A4). Se rodar `propose_changes.R` de novo na mesma cópia, a resposta deve ser "No differences from the current calendar".

## Opção C: adotar uma nova versão da planilha base (raro)

Só quando o grupo revisa a própria planilha base (novas colunas de ano, novos estoques, nova tabela de medidas).

1. Salve o novo arquivo em `data/` com outro nome (por exemplo `data/assessment_schedule_v2.xlsx`). Mantenha o antigo.
2. Em `config.R`, aponte `base_xlsx` para o novo arquivo e atualize `schedule_label` (aparece no rodapé do painel).
3. Se o novo arquivo já incorpora as mudanças do log, arquive o log (`git mv data/calendar_changes.csv data/archive/calendar_changes_until_v1.csv`) e comece um `data/calendar_changes.csv` novo, só com a linha de cabeçalho. Se não incorpora, mantenha o log.
4. Rode `Rscript run.R` e os testes, e faça o commit do arquivo novo, do `config.R` e do log juntos.

Para ver o que mudou entre as versões antes de arquivar o log, rode `Rscript propose_changes.R data/assessment_schedule_v2.xlsx` enquanto o `config.R` ainda aponta para a v1: as linhas propostas são a diferença entre a v2 e o calendário atual (v1 mais o log).

## Quando algo dá errado

| Mensagem | Significado e solução |
|---|---|
| `Change 'C006': 0 entries match (...)` | A entrada em `from_year` / `from_code` não existe no calendário atual. Confira o ano, a grafia do código e se uma mudança anterior já a moveu. |
| `Change 'C006': 2 entries match` | Duas entradas idênticas no calendário; não deveria acontecer. Avise. |
| `... would duplicate an existing entry` / `add duplicates an existing entry` | A célula de destino já tem esse código. |
| `move to the same year; use recode` | Você usou move para trocar só o código. |
| `Duplicate change_id '...'` | Duas linhas com o mesmo id. |
| `to_code '...' not in codes.csv` / `Unknown code in spreadsheet` | Erro de digitação no código, ou código novo que ainda não está em `data/codes.csv`. |
| `lacks column(s)` | O CSV foi salvo com ponto e vírgula ou perdeu o cabeçalho. Salve como CSV UTF-8 (delimitado por vírgulas). |
| `rec_defined must be TRUE, FALSE or blank` | O Excel traduziu TRUE (por exemplo para VERDADEIRO). Digite TRUE/FALSE à mão. |
| `not valid UTF-8` | O CSV foi salvo em outra codificação. Salve como CSV UTF-8. |
| `Set the working directory to the project folder` | Rode a partir da pasta do projeto ou abra `scrs-calendar.Rproj`. |
| `Stock(s) in the spreadsheet but missing from stocks.csv` (ou o inverso) | A planilha e `data/stocks.csv` listam estoques diferentes. Acrescente a linha em `stocks.csv`. |

## Checklist de cada mudança

1. Linha(s) em `data/calendar_changes.csv` com id novo, data, motivo e autor.
2. `data/stocks.csv` e `data/open_issues.csv` atualizados se a explicação mudou.
3. `Rscript run.R` roda e o resumo faz sentido.
4. Painel e planilha rastreada conferidos.
5. Testes passando.
6. Commit com o id na mensagem.
