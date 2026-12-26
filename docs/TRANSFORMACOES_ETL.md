# Transformações do ETL — DW Arboviroses Brasil (`v2.0.0`)

Este documento descreve **como cada atributo do DW nasce**: fonte, campo de origem, regra de transformação, tratamento de valores ausentes e forma de carga. Ele complementa o [Dicionário de Dados](DICIONARIO_DE_DADOS.md) — que define o que existe — com a linhagem atributo por atributo do pipeline `etl_dw_arboviroses.ipynb`.

As tabelas de mapeamento seguem a ordem **nome(s) original(is) na fonte → transformação → nome no DW**, atributo por atributo.

Convenções:

- **Direto:** valor copiado da fonte, com no máximo limpeza de tipo/formato.
- **Derivado:** valor calculado no ETL a partir de um ou mais campos de origem.
- **Lookup:** chave substituta resolvida contra uma dimensão já carregada.
- Registros cuja chave dimensional não pode ser resolvida (município, semana ou perfil inválidos) são **descartados da fato**; atributos demográficos inválidos caem nas categorias `Ignorado` das dimensões, preservando o registro.
- A carga é **idempotente**: reexecutar o notebook não duplica linhas. Fatos de eventos acumulam por `ON CONFLICT DO UPDATE` somando medidas; fatos de estado/indicadores substituem ou preservam via `COALESCE`, conforme a tabela.

---

## 1. Fluxo geral do pipeline (diagrama de atividades UML)

O fluxo abaixo segue a notação de diagrama de atividades da UML — nó inicial, ações, decisões e partições por responsabilidade — renderizado em Mermaid para exibição nativa no GitHub.

```mermaid
flowchart TD
    inicio((●)) --> config[0. Configuração, conexão e utilitários]
    config --> schema[1. Aplicar sql/schema.sql]

    subgraph FONTES["Partição: Extração"]
        schema --> dim[2. Dimensões conformadas]
        dim --> clima[3. Clima ERA5-Land / brclim]
        dim --> tabnet[4. Motor TabNet/DATASUS]
        tabnet --> pop[5. População por perfil]
        tabnet --> ind[6. Indicadores municipais e contexto censitário]
        tabnet --> cap[7. Capacidade da rede]
        dim --> sinan[8. Notificações SINAN - manual]
        dim --> sim[9. Óbitos SIM - FTP]
        dim --> sih[10. Internações SIH - FTP]
    end

    subgraph CARGA["Partição: Transformação e carga"]
        clima --> fato[(Tabelas fato)]
        pop --> fato
        ind --> fato
        cap --> fato
        sinan --> fato
        sim --> fato
        sih --> fato
    end

    fato --> marts[11. refresh_all_marts]
    marts --> decisao{Auditoria aprovada?}
    decisao -->|sim| publica[Publicar Git / Zenodo]
    decisao -->|não| corrige[Corrigir fonte ou regra]
    corrige --> dim
    publica --> fim((◉))
```

Ordem de dependência: as dimensões (seção 2) precedem todas as fatos, porque as chaves substitutas são resolvidas por lookup. A população total da seção 6 alimenta os denominadores de ACS/UBS e do saneamento SNIS. Os data marts e a auditoria (seção 11) fecham o pipeline.

### Fontes por modo de coleta

| Modo | Fontes |
| :--- | :--- |
| Automático (API) | IBGE Localidades e SIDRA, regiões de saúde SUS, e-Gestor AB/APS, Ipeadata/Atlas, Zenodo `brclim` |
| Automático (TabNet) | População por idade/sexo, CNES leitos/estabelecimentos/UBS/ACS, SIM infantil, SINASC |
| Automático (FTP DATASUS) | SIM (DORES), SIH (AIH reduzidas), CNES LT (leitos UTI) |
| Manual (arquivo local) | SINAN (3 agravos), SNIS/SINISA, SIOPS; Atlas Censo 2022 opcional |

---

## 2. Transformações compartilhadas

Funções utilitárias aplicadas por várias fatos (seção 0.2 do notebook):

| Transformação | Regra |
| :--- | :--- |
| Normalização de texto (`norm`) | Remove acentos (NFKD), colapsa espaços, caixa baixa. Usada para casar nomes de colunas, rótulos e categorias entre fontes. |
| Número brasileiro (`limpar_numero_br`) | Remove `%`, `R$` e espaços; converte `1.234,56` → `1234.56`; marcadores `-`, `--`, `...`, `x`, `n/a`, `nd`, `ni` viram `NULL`. |
| Semana epidemiológica | Domingo da semana da data; ano epidemiológico = ano da quarta-feira dessa semana; semana = ⌊(quarta − 1º de janeiro do ano epidemiológico)/7⌋ + 1. Padrão SINAN/CDC, domingo a sábado. |
| Código municipal | Extrai 6 ou 7 dígitos do campo de origem; 7 dígitos casa com `cod_ibge`, 6 dígitos casa com os seis primeiros dígitos (sistemas legados DATASUS, sem dígito verificador). |
| Sexo | `M`/`1`/masculino → `M`; `F`/`2`/`3`/feminino → `F`; demais → `I`. |
| Raça/cor | `1` Branca, `2` Preta, `3` Amarela, `4` Parda, `5` Indígena (códigos ou rótulos); demais → `Ignorado`. |
| Idade DATASUS (SINAN/SIM) | Decodifica o formato compactado: 4 dígitos com prefixo de unidade (0–3 = menor de 1 ano; 4xxx = xxx anos) e formato de 3 dígitos (0–399 = menor de 1 ano; 400–599 = idade − 400). Anos resultantes fora de [0, 130] → `Ignorado`. |
| Faixa etária | Anos completos agrupados em: Menor de 1 ano, 1 a 4, 5 a 9, …, 75 a 79, 80 e mais; inválido → `Ignorado`. |
| CID-10 → doença | Remove o ponto e casa por prefixo: `A90`/`A91` → Dengue; `A920` → Chikungunya; `A928`/`U069` → Zika. Demais códigos são filtrados fora. |
| Leitura de CSV seguro | Detecta codificação (UTF-16/UTF-8-SIG/Latin-1/CP1252), linha de cabeçalho e separador (`;`, `,` ou tabulação), tolerando os relatórios do TabNet com linhas de título e rodapé. |
| Arquivos DBC | Baixados do FTP do DATASUS com retomada/retry, convertidos DBC → DBF (`pyreaddbc`) e lidos só nas colunas necessárias. |

---

## 3. Dimensões

### `d_localidade`

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `id` | Direto, 7 dígitos com zeros à esquerda. | `cod_ibge` |
| `nome` | Direto, espaços aparados. | `municipio` |
| `sigla` | Sigla em caixa alta. | `uf` |
| `nome` | Direto; ausência → `Não informada`. | `regiao` |
| `no_regiao_saude` | Casamento pelo código municipal de 6 dígitos; coluna localizada por nome normalizado; vazio → `NULL`. Mapeamento único aplicado a toda a série. | `regiao_saude` |
| `no_macrorregiao_saude` | idem. | `macrorregiao_saude` |
| `latitude`, `longitude` | Numérico, arredondado a 6 casas; casamento pelo código de 7 dígitos; falha de download → `NULL` com aviso, sem interromper a carga. | `latitude`, `longitude` |

Carga: upsert por `cod_ibge`, atualizando os demais atributos.

### `d_tempo`

Gerada integralmente no ETL, sem fonte externa: enumera os dias de 25/12/2009 a 07/01/2026, converte cada data para (ano epidemiológico, semana, domingo) pela regra da seção 2 e mantém as semanas com ano epidemiológico entre 2010 e 2025.

| Atributo destino | Transformação |
| :--- | :--- |
| `data_semana` | Domingo de início da semana. |
| `ano`, `semana_epidemiologica` | Regra da quarta-feira (seção 2). |
| `mes` | Mês da quarta-feira da semana. |
| `trimestre` | ⌊(`mes` − 1)/3⌋ + 1. |
| `estacao` | Por `mes`, Hemisfério Sul: dez–fev Verão, mar–mai Outono, jun–ago Inverno, set–nov Primavera. |

Carga: upsert por (`ano`, `semana_epidemiologica`); unicidade de `data_semana` verificada por asserção.

### `d_doenca`, `d_perfil`, `d_raca_cor`, `d_gestacao`

Domínios fechados, semeados pelo ETL:

| Dimensão | Conteúdo semeado |
| :--- | :--- |
| `d_doenca` | (`A90`, Dengue), (`A92.0`, Chikungunya), (`A92.8`, Zika). Upsert por `codigo_agravo`. |
| `d_perfil` | Produto cartesiano das 19 faixas etárias ordenadas × sexos `M`, `F`, `I` = 57 linhas, com `ordem_faixa` de 1 a 19. Upsert por (`sexo`, `faixa_etaria`). |
| `d_raca_cor` | Branca, Preta, Amarela, Parda, Indígena, Ignorado. |
| `d_gestacao` | 7 combinações válidas: `S-1`, `S-2`, `S-3`, `S-I`, `N-A`, `A-A`, `I-I`. |

---

## 4. Tabelas fato

### `f_clima` (seção 3)

Fonte: arquivos Parquet de estatísticas zonais municipais do ERA5-Land, distribuídos pela comunidade `brclim` no Zenodo, baixados com retomada por `Range` e agregados com DuckDB.

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `date` | Data → semana epidemiológica (seção 2) → lookup em `d_tempo`. | `id_tempo` |
| `code_muni` | Lookup pelo código IBGE de 7 dígitos. | `id_localidade` |
| `2m_temperature_mean` | Média dos valores diários da semana. Se a média geral indicar Kelvin (> 100), subtrai 273,15. Arredondado a 2 casas. | `temperatura_media` |
| `2m_temperature_min` | Mínimo diário da semana; mesma conversão de unidade. | `temperatura_minima` |
| `2m_temperature_max` | Máximo diário da semana; mesma conversão. | `temperatura_maxima` |
| `total_precipitation_sum` | Soma diária da semana, em mm. Se o máximo geral indicar metros (< 1), multiplica por 1.000. | `precipitacao` |
| `rh_mean_mean` | Média semanal; resultado fora de [0, 100] → `NULL`. | `umidade_relativa` |

Detalhes: duplicidades diárias (mesmo município e data em arquivos distintos) são consolidadas por média antes da agregação semanal; `NaN` é excluído. A fato parte das linhas de temperatura média e associa as demais variáveis por `LEFT JOIN`, de modo que variável ausente vira `NULL` sem perder a semana. Carga: `TRUNCATE` + `COPY` (recarga completa).

### `f_populacao` (seção 5)

Fonte: TabNet MS/IBGE (`popsvs2024br.def` e fallbacks), uma consulta por ano e sexo, município × faixa etária detalhada.

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `Ano` | Direto, restrito a 2010–2025. | `ano` |
| `Município` | Extração do código (6/7 dígitos) → lookup. | `id_localidade` |
| `Sexo`, faixa etária | Rótulo normalizado para as faixas da dimensão (`Menor de 1 ano`, `80 e mais`, `Ignorado`, `X a Y`); coluna `Total` e rótulos não reconhecidos são ignorados. | `id_perfil` |
| população | Número brasileiro; negativo truncado em 0; arredondado a inteiro; duplicidades somadas no grão. | `populacao` |

Carga: upsert por (`ano`, `id_localidade`, `id_perfil`), substituindo o valor.

### `f_indicadores_municipais` (seção 6)

Fato montada por blocos de fonte, consolidados por (`ano`, `id_localidade`) com `combine_first` (primeiro valor não nulo) e gravados em dois upserts. No conflito de chave, cada medida segue `coluna = COALESCE(EXCLUDED.coluna, f_indicadores_municipais.coluna)`: valor novo não nulo substitui o gravado; valor novo nulo preserva o já existente.

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `V` (SIDRA `t/202`, variável 93; `t/4714`, variável 93; `t/6579`, variável 9324) | Direto, inteiro: Censo 2010 (`t/202`), Censo 2022 (`t/4714`) e EstimaPop dos demais anos (`t/6579`). **2023 interpolado:** média aritmética entre Censo 2022 e EstimaPop 2024, por ausência de estimativa oficial. | `populacao` |
| `V` (SIDRA `t/5938`, variável 37) | PIB municipal em mil R$; derivado: `V × 1.000 ÷ populacao`, 2 casas; população zero/ausente → `NULL`. | `pib_per_capita` |
| `V` (SIDRA `t/202`, variável 1000093; `t/9923`, variável 1000093) | Percentual direto dos Censos 2010 (`t/202`) e 2022 (`t/9923`), truncado em [0, 100], 2 casas. Só anos censitários; demais anos `NULL`. | `populacao_urbana` |
| colunas de ano | Derretimento (*melt*) das colunas anuais; número brasileiro; 2 casas. | `despesa_saude` |
| `populacao_atendida_agua`, `IAG0001` | SNIS: derivado `pop_atendida ÷ populacao × 100`; SINISA: percentual oficial direto. Ambos truncados em [0, 100], 2 casas. | `abast_agua` |
| `populacao_atendida_esgoto`, `IES0001` | Idem abastecimento de água. | `esgoto` |
| `IN015`, `IRS0001` | Percentual direto nas duas fontes, truncado em [0, 100], 2 casas. | `coleta_residuos` |
| `pcCoberturaAb`, `qtCobertura` | Percentual oficial mensal; competência detectada nos formatos `AAAAMM` e `MMAAAA`; **média dos meses do ano**; truncado em [0, 100], 2 casas. | `aps` |
| quantidade de ACS | Derivado: `qtd_acs ÷ populacao × 1.000`, 3 casas. | `acs` |
| quantidade de UBS | Derivado: `qtd_ubs ÷ populacao × 1.000`, 3 casas. | `ubs` |
| óbitos infantis, nascidos vivos | Derivado: `obitos_infantis × 1.000 ÷ nascidos_vivos`, 2 casas; nascidos vivos zero/ausente → `NULL`; óbito ausente tratado como 0. | `mortalidade_infantil` |

### `f_contexto_censitario` (seção 6.1)

Fonte: séries do Atlas do Desenvolvimento Humano via API OData do Ipeadata, nível municipal.

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `VALDATA` | Ano extraído da data; apenas ≥ 2010 (na prática, 2010). | `ano_referencia` |
| `ADH_IDHM` | Direto; fora de [0, 1] descartado; 3 casas. | `idhm` |
| `ADH_GINI` | Direto; fora de [0, 1] descartado; 3 casas. | `indice_gini` |
| `ADH_RDPC` | Direto; 2 casas. | `renda_per_capita` |
| `ADH_PMPOB` | Percentual direto; fora de [0, 100] descartado; 2 casas. | `vulneraveis_pobreza` |

As quatro séries são unidas por (`ano_referencia`, `id_localidade`) com `combine_first`; upsert com `COALESCE`.

### `f_capacidade_rede` (seção 7)

Quatro blocos mensais unidos por (`ano`, `mes`, `id_localidade_ocorrencia`) com `combine_first`:

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| quantidade SUS | Derretimento das colunas mensais (rótulos `jan/aaaa` ou `aaaa-mm`); número brasileiro; negativo → 0; inteiro. | `qtd_leitos_sus` |
| quantidade de estabelecimentos | Idem leitos SUS. | `qtd_estabelecimentos` |
| `QT_SUS` | Competência lida do nome do arquivo; filtra tipos de leito UTI (códigos 74–83 ou descrição contendo UTI/intensivo); soma `QT_SUS` por município; negativo → 0. | `qtd_leitos_uti` |
| `qtEsf`, `qtEap30`, `qtEap20`, `qtEsfr`, `qtEcr`, `qtEapp20`, `qtEapp30` | Soma mensal de `qtEsf + qtEap30 + qtEap20 + qtEsfr + qtEcr + qtEapp20 + qtEapp30` (tipos ausentes no retorno contam 0); duplicidades no grão consolidadas pelo máximo. | `qtd_equipes_aps` |

**Normalização final:** após a união dos blocos, `NULL` nas quatro medidas vira `0` apenas nas competências município-mês existentes — nenhuma linha artificial é criada. Carga: upsert por (`ano`, `mes`, `id_localidade_ocorrencia`), substituindo as medidas.

### `f_notificacao_arbovirose` (seção 8)

Fonte: microdados SINAN por agravo, arquivos locais em `dados/notificacoes/sinan/{dengue,chikungunya,zika}/`, lidos em blocos de 300 mil registros apenas nas colunas necessárias. Cada registro válido contribui 1 para as medidas indicadoras abaixo; o grão é a soma por chave dimensional.

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `DT_SIN_PRI`, `DT_NOTIFIC` | Data restrita à janela 2009–2026 → semana epidemiológica → lookup. Sem data válida, registro descartado. | `id_tempo` |
| `ID_MN_RESI`, `ID_MUNICIP` | Código 6/7 dígitos → lookup. Sem município válido, registro descartado. | `id_localidade_residencia` |
| agravo | Lookup pelo nome do agravo. | `id_doenca` |
| `CS_SEXO`, `NU_IDADE_N` | Sexo normalizado; idade DATASUS decodificada e agrupada em faixa (seção 2). | `id_perfil` |
| `CS_RACA` | Normalização da seção 2; inválido → `Ignorado`. | `id_raca_cor` |
| `CS_GESTANT` | 1/2/3 → `S` com trimestre 1/2/3; 4 → `S-I`; 5 → `N-A`; 6 → `A-A`; demais → `I-I`. Sexo masculino e faixas infantis (menor de 1, 1 a 4, 5 a 9) forçados para `A-A`. | `id_gestacao` |
| — | 1 por registro válido. | `qtd_notificacoes` |
| `CLASSI_FIN` | Indicador: dengue/chikungunya `≠ 5`; zika `≠ 2` (não descartado). Coluna ausente → 1. | `qtd_casos_provaveis` |
| `CLASSI_FIN` | Indicador: dengue `∈ {1,2,3,4,10,11,12}`; chikungunya `= 13`; zika `= 1`. | `qtd_casos_confirmados` |
| `CLASSI_FIN` | Indicador apenas dengue `∈ {2,3,4,11,12}`; chikungunya e zika gravam 0. | `qtd_casos_graves` |
| `EVOLUCAO` | Indicador `EVOLUCAO = 2` (óbito pelo agravo). | `qtd_obitos_notificacao` |

Carga: `TRUNCATE` inicial opcional (`LIMPAR_NOTIF_ANTES`) e upsert **aditivo** por chave dimensional — reprocessar um arquivo sem limpar soma de novo; a limpeza prévia é o caminho de recarga.

### `f_obito_arbovirose` (seção 9)

Fonte: microdados SIM do FTP do DATASUS (`DO{UF}{AAAA}.dbc`), filtrados na extração para causa básica de arbovirose e cacheados em Parquet anual; 2025 marcado como preliminar (`_prelim`).

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `DTOBITO` | Parse `DDMMAAAA` (fallback ISO) → semana epidemiológica → lookup. | `id_tempo` |
| `CODMUNRES` | Código 6/7 dígitos → lookup. | `id_localidade_residencia` |
| `CODMUNOCOR` | Idem; ocorrência inválida cai para a residência. | `id_localidade_ocorrencia` |
| `CAUSABAS` | CID-10 → doença por prefixo (seção 2); fora das arboviroses, registro filtrado. | `id_doenca` |
| `SEXO`, `IDADE` | Sexo normalizado; idade DATASUS decodificada e agrupada. | `id_perfil` |
| `RACACOR` | Normalização da seção 2. | `id_raca_cor` |
| — | 1 por óbito com a arbovirose como causa básica. | `qtd_obitos_sim` |
| `OBITOGRAV`, `OBITOPUERP` | Indicador: `OBITOGRAV = 1` ou `OBITOPUERP ∈ {1, 2}` (gestação ou puerpério). | `qtd_obitos_gestacao` |

Carga: `TRUNCATE` inicial opcional e upsert substituindo as medidas no grão (a agregação anual completa é regravada).

### `f_internacao_arbovirose` (seção 10)

Fonte: AIH reduzidas do SIH/SUS no FTP do DATASUS (`RD{UF}{AA}{MM}.dbc`), com `BAIXAR_SIH_AUTO = True`, filtradas na extração para diagnóstico principal de arbovirose e cacheadas em Parquet anual. Anos já cacheados em `dados/sih/sih_{ano}.parquet` são reaproveitados e não baixados novamente, salvo `SOBRESCREVER_SIH_ANO = True`.

| Nome(s) original(is) na fonte | Transformação | Nome no DW |
| :--- | :--- | :--- |
| `DT_INTER` | Parse `AAAAMMDD` → semana epidemiológica → lookup. | `id_tempo` |
| `MUNIC_RES` | Código 6/7 dígitos → lookup. | `id_localidade_residencia` |
| `MUNIC_MOV` | Idem. | `id_localidade_ocorrencia` |
| `DIAG_PRINC` | CID-10 → doença por prefixo; fora das arboviroses, registro filtrado. | `id_doenca` |
| `SEXO`, `COD_IDADE`, `IDADE` | Sexo normalizado; idade convertida para anos pela unidade (`COD_IDADE` 2/3 = menor de 1 ano; 4 = anos; 5 = 100 + idade). **Divergência da implementação atual:** `_faixa_etaria_sih` gera faixas decenais (`20 a 29`, `30 a 39`, …, `70 a 79`), mas `d_perfil` contém 19 faixas ordenadas — Menor de 1 ano, 1 a 4, 5 a 9, …, 75 a 79, 80 e mais, Ignorado. O lookup (`sexo`, `faixa_etaria`) não encontra as faixas decenais de 20 a 79 anos, produz `id_perfil` nulo e esses registros são descartados. A correção é gerar diretamente as faixas quinquenais de `d_perfil` e recarregar a fato. | `id_perfil` |
| `RACA_COR` | Normalização da seção 2. | `id_raca_cor` |
| — | 1 por AIH. | `qtd_internacoes` |
| `MORTE` | Indicador `MORTE = 1`. | `qtd_obitos_hospitalares` |
| `DIAS_PERM` | Numérico; ausente → 0; negativo → 0; inteiro. | `dias_permanencia` |
| `UTI_MES_TO` | Idem dias de permanência. | `dias_uti` |
| `VAL_TOT` | Numérico em R$; ausente → 0; negativo → 0; 2 casas. | `valor_sus` |

Carga: `TRUNCATE` inicial opcional e upsert aditivo por chave dimensional, como nas notificações.

---

## 5. Data marts e auditoria (seção 11)

Os seis data marts são *materialized views* definidas em `sql/schema.sql`, atualizadas por `CALL refresh_all_marts();` — não há transformação fora do banco nessa etapa. Na sequência, a auditoria verifica e reporta:

1. **Dimensões:** contagem de linhas contra o esperado (5.571 / 835 / 3 / 57 / 6 / 7).
2. **Fatos:** linhas, intervalo de anos, anos distintos e municípios distintos contra o período nominal.
3. **Completude:** percentual de não nulos dos indicadores municipais, das medidas de capacidade, do clima e do contexto censitário.
4. **Data marts:** presença em `pg_matviews` como populados e contagem de linhas.
5. **Integridade:** chaves estrangeiras nulas nas fatos de notificação, óbito e internação.

Os relatórios são salvos em `dados/auditoria/` (`completude_dw_v2_*.json` e `completude_indicadores_v2_*.csv`), com as notas metodológicas da versão embutidas no JSON.

## 6. Regras de recarga e idempotência

| Tabela | Recarga completa | Reexecução sem limpeza |
| :--- | :--- | :--- |
| Dimensões | Upsert por chave natural | Atualiza atributos, sem duplicar |
| `f_clima` | `TRUNCATE` + `COPY` | Substitui integralmente |
| `f_populacao` | Upsert substituindo | Substitui valores no grão |
| `f_indicadores_municipais`, `f_contexto_censitario` | Upsert com `COALESCE` | Valor novo nulo preserva o gravado |
| `f_capacidade_rede` | Upsert substituindo | Substitui medidas no grão |
| `f_notificacao_arbovirose`, `f_internacao_arbovirose` | `TRUNCATE` (flag `LIMPAR_*_ANTES`) + upsert aditivo | **Soma de novo** — não reexecutar sem limpar |
| `f_obito_arbovirose` | `TRUNCATE` (flag) + upsert substituindo | Substitui medidas no grão |
| Data marts | `refresh_all_marts()` | Recalcula a partir das fatos |

Arquivos já baixados (FTP, TabNet, API, Zenodo) são reaproveitados do cache em `dados/`; as flags `SOBRESCREVER_*` forçam novo download quando a fonte publica revisão.
