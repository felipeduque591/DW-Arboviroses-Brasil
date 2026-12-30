# Dicionário de Dados — DW Arboviroses Brasil (`v2.0.0`)

Documentação das dimensões conformadas, tabelas fato e *data marts* materializados do Data Warehouse de arboviroses, implementado em PostgreSQL e construído pelo pipeline `etl_dw_arboviroses.ipynb`. A cobertura nominal é de **5.571 municípios brasileiros, de 2010 a 2025**, para **dengue, chikungunya e zika**. A linhagem de cada atributo — nome original na fonte, transformação e nome no DW — está em [TRANSFORMACOES_ETL.md](TRANSFORMACOES_ETL.md), na raiz do repositório.

> **Versão:** 2.0.0
> **Escopo:** dengue, chikungunya e zika, 2010–2025
> **Modelo:** constelação de fatos — 6 dimensões conformadas, 8 tabelas fato e 6 *data marts* materializados
> **Versão anterior:** v1.0.1 (somente dengue), DOI [10.5281/zenodo.25534859](https://doi.org/10.5281/zenodo.25534859)
> **DOI conceitual do conjunto:** [10.5281/zenodo.24680131](https://doi.org/10.5281/zenodo.24680131)
>
> A v2.0.0 é incompatível com a v1: o escopo passa a cobrir três arboviroses, o esquema foi redesenhado, unidades foram revistas e novas fontes foram integradas. Consultas escritas para a v1 não funcionam sem adaptação (ver seção 7, migração).

## Convenções

- **PK:** chave primária; **FK:** chave estrangeira; **UK:** restrição de unicidade.
- Chaves substitutas (`id_*`) são geradas no PostgreSQL; códigos naturais (`cod_ibge`, `codigo_agravo`) são preservados como atributos.
- Fatos semanais ligam-se a `d_tempo`; fatos mensais e anuais carregam `ano`/`mes` como atributos próprios, sem ligação a `d_tempo`, para facilitar a leitura analítica.
- `NULL` significa **valor não disponível na fonte** — não publicado, não consolidado ou fora da janela de disponibilidade. Valores ausentes não são imputados, com duas exceções documentadas: a interpolação populacional de 2023 e a normalização de zeros em `f_capacidade_rede`.
- O período **2010–2025** é nominal. A disponibilidade efetiva varia por tabela e por indicador (ver seção 5).
- Os tipos físicos seguem `sql/schema.sql`, versionado na mesma tag `v2.0.0`. Em caso de divergência entre este dicionário e o DDL, o DDL prevalece e o dicionário deve ser corrigido.

---

## 1. Dimensões conformadas

### `d_localidade` — 5.571 linhas

Cadastro dos municípios brasileiros, enriquecido com a territorialização do SUS e centroides geográficos.

| Coluna | Tipo | Chave | Descrição / domínio | Fonte |
| :--- | :--- | :---: | :--- | :--- |
| `id_localidade` | `INT` | PK | Chave substituta do município | Gerada no PostgreSQL |
| `cod_ibge` | `INT` | UK | Código oficial do município no IBGE, 7 dígitos | IBGE — API de Localidades |
| `municipio` | `VARCHAR` | — | Nome oficial do município | IBGE |
| `uf` | `CHAR(2)` | — | Sigla da Unidade Federativa | IBGE |
| `regiao` | `VARCHAR` | — | Região geográfica (Norte, Nordeste, Centro-Oeste, Sudeste, Sul) | IBGE |
| `regiao_saude` | `VARCHAR` | — | Região de saúde do SUS; `NULL` quando o vínculo não está disponível | Ministério da Saúde / OpenDataSUS |
| `macrorregiao_saude` | `VARCHAR` | — | Macrorregião de saúde do SUS; `NULL` quando indisponível | Ministério da Saúde / OpenDataSUS |
| `latitude` | `NUMERIC` | — | Latitude do centroide municipal, em graus decimais | `kelvins/municipios-brasileiros` (GitHub, acesso em 2026-12) |
| `longitude` | `NUMERIC` | — | Longitude do centroide municipal, em graus decimais | idem |

> Região e macrorregião de saúde vêm de um mapeamento territorial de referência único do Ministério da Saúde, aplicado a toda a série; não são reconstruídas ano a ano. Mudanças históricas de territorialização, portanto, não aparecem.
>
> Latitude/longitude são centroides para visualização, não sedes municipais oficiais. A proveniência (repositório público de terceiros) está declarada; migração futura para a malha oficial do IBGE está prevista.

### `d_tempo` — 835 linhas

Calendário epidemiológico no padrão SINAN/CDC, semanas de domingo a sábado, 2010–2025.

| Coluna | Tipo | Chave | Descrição / domínio | Fonte |
| :--- | :--- | :---: | :--- | :--- |
| `id_tempo` | `INT` | PK | Chave substituta da semana epidemiológica | Gerada no PostgreSQL |
| `data_semana` | `DATE` | UK | Domingo de início da semana epidemiológica | Derivado |
| `ano` | `SMALLINT` | UK* | Ano epidemiológico, 2010–2025 | Derivado |
| `mes` | `SMALLINT` | — | Mês de referência da semana (mês da quarta-feira da semana), 1–12 | Derivado |
| `semana_epidemiologica` | `SMALLINT` | UK* | Número da semana epidemiológica, 1–53 | Derivado (SINAN/CDC) |
| `trimestre` | `SMALLINT` | — | Trimestre do mês de referência, 1–4 | Derivado |
| `estacao` | `VARCHAR` | — | Estação do ano no Hemisfério Sul: Verão, Outono, Inverno, Primavera | Derivado |

\* Unicidade composta: `UNIQUE (ano, semana_epidemiologica)`.

> O ano epidemiológico não coincide necessariamente com o ano civil nas semanas de fronteira: uma semana que começa no fim de dezembro pode pertencer ao ano epidemiológico seguinte. Agregações anuais sobre fatos semanais devem usar `d_tempo.ano`, não o ano de `data_semana`.

### `d_doenca` — 3 linhas

| Coluna | Tipo | Chave | Descrição / domínio | Fonte |
| :--- | :--- | :---: | :--- | :--- |
| `id_doenca` | `SMALLINT` | PK | Chave substituta do agravo | Gerada no PostgreSQL |
| `codigo_agravo` | `VARCHAR` | UK | Código CID-10 de referência: `A90` (dengue), `A92.0` (chikungunya), `A92.8` (zika) | CID-10 |
| `doenca` | `VARCHAR` | — | Nome do agravo: Dengue, Chikungunya, Zika | — |

> As correspondências de códigos entre SINAN, SIM (causa básica) e SIH (diagnóstico principal) são resolvidas no ETL; a dimensão guarda apenas o código CID-10 de referência.

### `d_perfil` — 57 linhas

Combinações de sexo × faixa etária: 3 × 19.

| Coluna | Tipo | Chave | Descrição / domínio | Fonte |
| :--- | :--- | :---: | :--- | :--- |
| `id_perfil` | `INT` | PK | Chave substituta do perfil | Gerada no PostgreSQL |
| `sexo` | `CHAR(1)` | UK* | `M` masculino, `F` feminino, `I` ignorado | SINAN/SIM/SIH |
| `faixa_etaria` | `VARCHAR` | UK* | Faixa etária: Menor de 1 ano, 1 a 4, 5 a 9, …, 75 a 79, 80 e mais, Ignorado | Derivado no ETL |
| `ordem_faixa` | `SMALLINT` | — | Ordem da faixa para ordenação analítica, 1–19 | Derivado |

\* Unicidade composta: `UNIQUE (sexo, faixa_etaria)`.

> As faixas são quinquenais a partir dos 5 anos, com recortes próprios para a primeira infância (menor de 1 ano; 1 a 4). `Ignorado` preserva registros sem idade válida em vez de descartá-los.

### `d_raca_cor` — 6 linhas

| Coluna | Tipo | Chave | Descrição / domínio | Fonte |
| :--- | :--- | :---: | :--- | :--- |
| `id_raca_cor` | `SMALLINT` | PK | Chave substituta | Gerada no PostgreSQL |
| `raca_cor` | `VARCHAR` | UK | Branca, Preta, Amarela, Parda, Indígena, Ignorado | SINAN/SIM/SIH |

> `Ignorado` concentra registros sem preenchimento válido. A completude do preenchimento de raça/cor varia por agravo, ano e UF; análises de equidade devem reportar a proporção de ignorados no recorte.

### `d_gestacao` — 7 linhas

Condição gestacional e trimestre, restrita às combinações válidas.

| Coluna | Tipo | Chave | Descrição / domínio | Fonte |
| :--- | :--- | :---: | :--- | :--- |
| `id_gestacao` | `SMALLINT` | PK | Chave substituta | Gerada no PostgreSQL |
| `condicao_gestacao` | `CHAR(1)` | UK* | `S` gestante, `N` não gestante, `A` não se aplica, `I` ignorado | SINAN |
| `trimestre_gestacao` | `CHAR(1)` | UK* | `1`, `2`, `3`, `I` ignorado, `A` não se aplica | SINAN |

\* Unicidade composta: `UNIQUE (condicao_gestacao, trimestre_gestacao)`. Combinações existentes: `S-1`, `S-2`, `S-3`, `S-I`, `N-A`, `A-A`, `I-I`.

> Registros do sexo masculino e das faixas infantis (menor de 1 ano, 1 a 4, 5 a 9) são normalizados para `A-A` (não se aplica), independentemente do preenchimento original.

---

## 2. Tabelas fato

### `f_notificacao_arbovirose` — 13.909.889 linhas

**Grão:** semana epidemiológica × município de residência × doença × perfil × raça/cor × gestação.
**Período:** 2010–2025 · **Municípios presentes:** 5.565.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `id_tempo` | `INT` | PK, FK | — | Semana epidemiológica de início dos sintomas (fallback: data de notificação) | SINAN |
| `id_localidade_residencia` | `INT` | PK, FK | — | Município de residência (fallback: município de notificação) | SINAN |
| `id_doenca` | `SMALLINT` | PK, FK | — | Agravo | SINAN |
| `id_perfil` | `INT` | PK, FK | — | Sexo × faixa etária | SINAN |
| `id_raca_cor` | `SMALLINT` | PK, FK | — | Raça/cor | SINAN |
| `id_gestacao` | `SMALLINT` | PK, FK | — | Condição/trimestre gestacional | SINAN |
| `qtd_notificacoes` | `INT` | — | Contagem | Registros de notificação no recorte | SINAN |
| `qtd_casos_provaveis` | `INT` | — | Contagem | Casos prováveis (não descartados na classificação final) | SINAN `CLASSI_FIN` |
| `qtd_casos_confirmados` | `INT` | — | Contagem | Casos confirmados segundo o critério de cada agravo | SINAN `CLASSI_FIN` |
| `qtd_casos_graves` | `INT` | — | Contagem | Casos graves; **preenchido apenas para dengue** (ver nota) | SINAN `CLASSI_FIN` |
| `qtd_obitos_notificacao` | `INT` | — | Contagem | Óbitos registrados na evolução do caso notificado | SINAN `EVOLUCAO` |

**Classificação final (`CLASSI_FIN`) por agravo:**

| Medida | Dengue | Chikungunya | Zika |
| :--- | :--- | :--- | :--- |
| Provável | `CLASSI_FIN ≠ 5` (não descartado) | `CLASSI_FIN ≠ 5` | `CLASSI_FIN ≠ 2` |
| Confirmado | `CLASSI_FIN ∈ {1,2,3,4,10,11,12}` | `CLASSI_FIN = 13` | `CLASSI_FIN = 1` |
| Grave | `CLASSI_FIN ∈ {2,3,4,11,12}` | — (0) | — (0) |

> **Casos graves são comparáveis sobretudo para dengue.** Para chikungunya e zika a medida é gravada como 0 por ausência de classificação equivalente na fonte, não por ausência de gravidade clínica.
>
> **Chikungunya e zika começam depois:** a transmissão autóctone e a notificação sistemática datam de aproximadamente 2014/2015 (chikungunya) e 2015/2016 (zika). Ausência de linhas nos anos iniciais não significa zero epidemiológico comparável ao da dengue.
>
> **Espírito Santo, 2020+:** o estado migrou suas notificações para o sistema estadual e-SUS VS, com sub-registro expressivo nos arquivos nacionais do SINAN. Análises temporais ou territoriais que incluam o ES devem tratar essa quebra.
>
> `qtd_obitos_notificacao` é o óbito **da notificação**. Não deve ser somado aos óbitos do SIM (`f_obito_arbovirose`): são sistemas distintos, com coberturas e critérios diferentes.

### `f_obito_arbovirose` — 17.350 linhas

**Grão:** semana epidemiológica do óbito × residência × ocorrência × doença × perfil × raça/cor.
**Período:** 2010–2025 · **Municípios de residência presentes:** 2.876.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `id_tempo` | `INT` | PK, FK | — | Semana epidemiológica da data do óbito | SIM `DTOBITO` |
| `id_localidade_residencia` | `INT` | PK, FK | — | Município de residência | SIM `CODMUNRES` |
| `id_localidade_ocorrencia` | `INT` | PK, FK | — | Município de ocorrência do óbito | SIM `CODMUNOCOR` |
| `id_doenca` | `SMALLINT` | PK, FK | — | Agravo pela causa básica (CID-10) | SIM `CAUSABAS` |
| `id_perfil` | `INT` | PK, FK | — | Sexo × faixa etária | SIM |
| `id_raca_cor` | `SMALLINT` | PK, FK | — | Raça/cor | SIM `RACACOR` |
| `qtd_obitos_sim` | `INT` | — | Contagem | Óbitos com a arbovirose como causa básica | SIM |
| `qtd_obitos_gestacao` | `INT` | — | Contagem | Subconjunto dos óbitos em gestação ou puerpério | SIM `OBITOGRAV`/`OBITOPUERP` |

> **Por que uma fato separada:** os microdados do SIM não trazem trimestre gestacional comparável ao do SINAN; compartilhar a fato de notificação exigiria fabricar valores `Ignorado` na dimensão de gestação. A separação preserva residência e ocorrência e mantém cada sistema de mortalidade íntegro. As duas medidas de óbito do DW (notificação e SIM) **nunca devem ser somadas**.
>
> **2025 é preliminar:** os microdados de 2025 são salvos como preliminares no ETL e permanecem sujeitos a revisão oficial do SIM.

### `f_internacao_arbovirose` — 847.100 linhas

**Grão:** semana epidemiológica × residência × ocorrência × doença × perfil × raça/cor.
**Período:** 2010–2025 · **Municípios de residência presentes:** 5.374.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `id_tempo` | `INT` | PK, FK | — | Semana epidemiológica da internação | SIH/SUS |
| `id_localidade_residencia` | `INT` | PK, FK | — | Município de residência do paciente | SIH/SUS |
| `id_localidade_ocorrencia` | `INT` | PK, FK | — | Município do estabelecimento hospitalar | SIH/SUS |
| `id_doenca` | `SMALLINT` | PK, FK | — | Agravo pelo diagnóstico principal (CID-10) | SIH/SUS |
| `id_perfil` | `INT` | PK, FK | — | Sexo × faixa etária | SIH/SUS |
| `id_raca_cor` | `SMALLINT` | PK, FK | — | Raça/cor | SIH/SUS |
| `qtd_internacoes` | `INT` | — | Contagem | Autorizações de Internação Hospitalar (AIH) no recorte | SIH/SUS |
| `qtd_obitos_hospitalares` | `INT` | — | Contagem | AIH com desfecho óbito | SIH/SUS |
| `dias_permanencia` | `INT` | — | Dias | Soma dos dias de permanência hospitalar | SIH/SUS |
| `dias_uti` | `INT` | — | Dias | Soma dos dias em UTI | SIH/SUS |
| `valor_sus` | `NUMERIC(14,2)` | — | R$ | Valor total pago pelo SUS pelas AIH do recorte | SIH/SUS |

> O SIH cobre internações **financiadas pelo SUS** e conta **AIH, não pessoas únicas**: um mesmo paciente pode gerar mais de uma AIH. Internações na rede privada/suplementar não estão incluídas. O par residência × ocorrência permite analisar fluxo hospitalar e deslocamento para internação.

### `f_capacidade_rede` — 1.069.206 linhas

**Grão:** ano × mês × município de ocorrência do recurso.
**Período:** 2010–2025 (192 competências) · **Municípios:** 5.571.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `ano` | `SMALLINT` | PK | Ano | Ano da competência | CNES/e-Gestor |
| `mes` | `SMALLINT` | PK | Mês | Mês da competência, 1–12 | CNES/e-Gestor |
| `id_localidade_ocorrencia` | `INT` | PK, FK | — | Município onde o recurso está instalado | CNES/e-Gestor |
| `qtd_leitos_sus` | `INT` | — | Leitos | Leitos SUS cadastrados | CNES via TabNet (`leiintbr.def`) |
| `qtd_leitos_uti` | `INT` | — | Leitos | Leitos de UTI cadastrados | CNES FTP (arquivos LT) |
| `qtd_estabelecimentos` | `INT` | — | Estabelecimentos | Estabelecimentos de saúde cadastrados | CNES via TabNet (`estabbr.def`) |
| `qtd_equipes_aps` | `INT` | — | Equipes | Equipes de Atenção Primária ativas/financiadas na competência | API e-Gestor AB/APS |

**Definição de `qtd_equipes_aps`:** soma de todos os tipos de equipe retornados pela API do e-Gestor na competência — `qtEsf + qtEap30 + qtEap20 + qtEsfr + qtEcr + qtEapp20 + qtEapp30` (Saúde da Família, Atenção Primária 20h/30h, Ribeirinha, Consultório na Rua e Atenção Primária Prisional 20h/30h). Não é contagem de profissionais nem de UBS, e as equipes somadas não são equivalentes em cobertura populacional.

> **Semântica do zero:** valores `NULL` das quatro medidas são normalizados para `0` **apenas nas competências município-mês já existentes**, sem criar linhas artificiais. Zero significa ausência registrada do recurso naquela competência; para filtrar presença efetiva, use `> 0`.
>
> **Medida semiaditiva:** capacidade é estoque mensal. Somar municípios dentro do mesmo mês é válido; somar meses não é — para séries anuais, use média, mediana ou a competência de referência (ex.: dezembro).
>
> Leito cadastrado no CNES não significa leito livre, funcionante ou com equipe completa. É capacidade instalada declarada.

### `f_clima` — 4.645.105 linhas

**Grão:** semana epidemiológica × município.
**Período:** 2010–2025 · **Municípios presentes:** 5.563.

| Coluna | Tipo | Chave | Unidade | Agregação semanal | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| `id_tempo` | `INT` | PK, FK | — | — | Semana epidemiológica | Derivado |
| `id_localidade` | `INT` | PK, FK | — | — | Município | IBGE |
| `temperatura_media` | `DOUBLE PRECISION` | — | °C | `AVG` | Temperatura média do ar a 2 m | ERA5-Land via `brclim` |
| `temperatura_minima` | `DOUBLE PRECISION` | — | °C | `MIN` | Temperatura mínima da semana | ERA5-Land via `brclim` |
| `temperatura_maxima` | `DOUBLE PRECISION` | — | °C | `MAX` | Temperatura máxima da semana | ERA5-Land via `brclim` |
| `precipitacao` | `DOUBLE PRECISION` | — | mm | `SUM` | Precipitação acumulada na semana | ERA5-Land via `brclim` |
| `umidade_relativa` | `DOUBLE PRECISION` | — | % | `AVG` | Umidade relativa média; valores fora de [0, 100] são anulados | ERA5-Land via `brclim` |

> As variáveis derivam de estatísticas zonais municipais do ERA5-Land (média espacial dentro do polígono municipal), distribuídas pelo projeto `brclim`. É uma reanálise climática, não medição de estações municipais. Oito municípios não têm série climática completa no recorte.

### `f_populacao` — 3.208.356 linhas

**Grão:** ano × município × perfil (sexo × faixa etária).
**Período:** 2010–2025 · **Municípios:** 5.571.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `ano` | `SMALLINT` | PK | Ano | Ano de referência | IBGE/MS/DATASUS |
| `id_localidade` | `INT` | PK, FK | — | Município de residência | IBGE |
| `id_perfil` | `INT` | PK, FK | — | Sexo × faixa etária | Derivado |
| `populacao` | `INT` | — | Habitantes | População residente estimada no recorte | TabNet MS/IBGE (`popsvs2024br.def`) |

> Denominador para incidência por idade/sexo e padronização etária. A soma por perfil deve ser conferida contra `f_indicadores_municipais.populacao` (total municipal); pequenas diferenças decorrem de arredondamentos e revisões de estimativa entre fontes.

### `f_indicadores_municipais` — 89.121 linhas

**Grão:** ano × município.
**Período nominal:** 2010–2025 · **Municípios:** 5.571.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `ano` | `SMALLINT` | PK | Ano | Ano de referência | — |
| `id_localidade` | `INT` | PK, FK | — | Município | IBGE |
| `populacao` | `INT` | — | Habitantes | População residente total (censitária ou estimada) | IBGE/SIDRA |
| `pib_per_capita` | `NUMERIC(12,2)` | — | R$/habitante | PIB municipal per capita | IBGE/SIDRA |
| `populacao_urbana` | `NUMERIC(5,2)` | — | % | Percentual da população em área urbana | IBGE/SIDRA |
| `despesa_saude` | `NUMERIC(12,2)` | — | R$/habitante | Despesa total em saúde por habitante | SIOPS |
| `abast_agua` | `NUMERIC(5,2)` | — | % | Cobertura de abastecimento de água | SNIS (≤2022) / SINISA (≥2023) |
| `esgoto` | `NUMERIC(5,2)` | — | % | Cobertura de esgotamento sanitário | SNIS / SINISA |
| `coleta_residuos` | `NUMERIC(5,2)` | — | % | Cobertura de coleta de resíduos sólidos | SNIS / SINISA |
| `aps` | `NUMERIC(7,2)` | — | % | Cobertura populacional estimada da Atenção Primária, truncada em [0, 100] | API e-Gestor AB/APS |
| `acs` | `NUMERIC(6,3)` | — | Por 1.000 hab. | Agentes Comunitários de Saúde (CBO 515105) por mil habitantes | CNES via TabNet |
| `ubs` | `NUMERIC(6,3)` | — | Por 1.000 hab. | Unidades Básicas de Saúde por mil habitantes | CNES via TabNet |
| `mortalidade_infantil` | `NUMERIC(6,2)` | — | Por 1.000 nascidos vivos | Óbitos infantis ÷ nascidos vivos × 1.000 | SIM e SINASC via TabNet |

> **Unidades:** coberturas são proporções e ficam em **percentual** (`abast_agua`, `esgoto`, `coleta_residuos`, `populacao_urbana`, `aps`). Densidades de recurso são contagens normalizadas e ficam **por mil habitantes** (`acs`, `ubs`). A cobertura APS já vem em percentual da fonte oficial (`pcCoberturaAb`/`qtCobertura`); o truncamento em 100 descarta valores acima de 100% decorrentes de defasagem populacional.
>
> **População de 2023 é interpolada:** sem EstimaPop oficial para 2023, o valor é a média aritmética entre o Censo 2022 e a EstimaPop 2024.
>
> **Disponibilidade desigual:** PIB municipal tem defasagem de publicação; saneamento muda de SNIS para SINISA em 2023 e a coleta de resíduos tem janela curta; população urbana é censitária. `NULL` indica indisponibilidade na fonte, não zero. A completude medida está na seção 5.

### `f_contexto_censitario` — 5.564 linhas

**Grão:** ano de referência × município.
**Período:** 2010 (ano censitário) · **Municípios presentes:** 5.564.

| Coluna | Tipo | Chave | Unidade | Descrição | Fonte |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `ano_referencia` | `SMALLINT` | PK | Ano | Ano censitário de referência | Atlas/Ipeadata |
| `id_localidade` | `INT` | PK, FK | — | Município | IBGE |
| `idhm` | `NUMERIC(4,3)` | — | 0 a 1 | Índice de Desenvolvimento Humano Municipal | Atlas do Desenvolvimento Humano via Ipeadata (`ADH_IDHM`) |
| `indice_gini` | `NUMERIC(4,3)` | — | 0 a 1 | Índice de Gini de desigualdade de renda | Atlas via Ipeadata (`ADH_GINI`) |
| `renda_per_capita` | `NUMERIC(12,2)` | — | R$ | Renda domiciliar per capita | Atlas via Ipeadata (`ADH_RDPC`) |
| `vulneraveis_pobreza` | `NUMERIC(5,2)` | — | % | Percentual de vulneráveis à pobreza | Atlas via Ipeadata (`ADH_PMPOB`) |

> Indicadores censitários ficam nesta fato própria, sem repetição anual artificial. A linha atual é 2010; uma linha de 2022 será acrescentada quando houver atualização comparável do Atlas. Sete municípios criados após o Censo 2010 não têm linha.

---

## 3. Data marts materializados

Seis *materialized views* pré-agregadas e indexadas, atualizadas por `CALL refresh_all_marts();`, voltadas ao consumo analítico (Tableau Public e aprendizado de máquina) sem varrer as fatos completas. A definição física de cada mart está em `sql/schema.sql`.

| Mart | Grão | Linhas | Uso principal |
| :--- | :--- | ---: | :--- |
| `dm_panorama_anual_municipio` | Ano × município × doença | 267.363 | Panorama anual: casos, óbitos, incidência e indicadores municipais |
| `dm_perfil_demografico_anual` | Ano × município × doença × perfil | 9.625.068 | Pirâmides etárias e incidência por idade/sexo |
| `dm_equidade_raca_gestacao` | Ano × doença × raça/cor × gestação (agregado) | 68.220 | Equidade: distribuição por raça/cor e gestação |
| `dm_semanal_clima_arbovirose` | Semana × município × doença | 13.935.315 | Série semanal com clima, incluindo semanas de zero casos |
| `dm_fluxo_hospitalar_mensal` | Mês × residência × ocorrência | 227.149 | Fluxo hospitalar residência–ocorrência |
| `dm_capacidade_assistencial` | Ano × mês × município | 1.069.206 | Capacidade instalada da rede assistencial |

> Os marts são derivados: qualquer divergência entre mart e fato deve ser resolvida a favor da fato, com novo `refresh_all_marts()`.

---

## 4. Integridade e auditoria da carga

Resultados da célula de auditoria do ETL sobre a carga v2.0.0:

- As 6 dimensões estão nos volumes esperados (5.571 / 835 / 3 / 57 / 6 / 7).
- Nenhuma chave estrangeira nula em `f_notificacao_arbovirose`, `f_obito_arbovirose` e `f_internacao_arbovirose`.
- As 8 fatos cobrem o período nominal; `f_contexto_censitario` cobre apenas 2010, por desenho.
- Os 6 data marts estão populados.
- A auditoria salva relatórios em `dados/auditoria/` (JSON de completude e CSV de indicadores) a cada execução.

## 5. Completude medida (indicadores e capacidade)

Percentual de linhas não nulas na carga v2.0.0. Valores baixos refletem, em geral, janelas de disponibilidade da fonte — não erro de carga — e devem ser lidos junto das notas de cada tabela.

| Tabela.coluna | Completude |
| :--- | ---: |
| `f_indicadores_municipais.populacao` | 99,99% |
| `f_indicadores_municipais.pib_per_capita` | 87,48% |
| `f_indicadores_municipais.despesa_saude` | 99,70% |
| `f_indicadores_municipais.abast_agua` | 92,35% |
| `f_indicadores_municipais.esgoto` | 44,68% |
| `f_indicadores_municipais.coleta_residuos` | 16,26% |
| `f_indicadores_municipais.aps` | 99,98% |
| `f_indicadores_municipais.acs` | 98,86% |
| `f_indicadores_municipais.ubs` | 99,87% |
| `f_indicadores_municipais.mortalidade_infantil` | 99,98% |
| `f_indicadores_municipais.populacao_urbana` | 12,49% |
| `f_capacidade_rede` (4 medidas, após normalização) | 100% |
| `f_clima` (temperatura, precipitação, umidade) | 100% nas linhas carregadas |
| `f_contexto_censitario` (`idhm`, `indice_gini`) | 100% nas linhas carregadas |

> Para publicação e análise, a completude deve ser reportada **por ano**, separando ausência esperada (fonte ainda não publicou) de lacuna de carga. Pequenos furos de grade existem: `f_indicadores_municipais` tem 89.121 linhas contra 89.136 da grade completa 5.571 × 16, e `f_capacidade_rede` tem 1.069.206 contra 1.069.632 da grade 5.571 × 192 meses.

## 6. Notas de interpretação

- **Notificação ≠ caso confirmado.** Use `qtd_casos_provaveis` ou `qtd_casos_confirmados` conforme a pergunta; `qtd_notificacoes` inclui descartados.
- **Dois sistemas de mortalidade, nunca somados.** Óbito da notificação (SINAN) e óbito por causa básica (SIM) medem coisas diferentes, com coberturas distintas.
- **Definições diferem por agravo.** Critérios de confirmação e gravidade não são homogêneos entre dengue, chikungunya e zika; comparações diretas de gravidade só são sustentáveis para dengue.
- **Quebras de série conhecidas:** entrada da chikungunya (~2014/2015) e da zika (~2015/2016); migração do Espírito Santo para o e-SUS VS (2020+); transição SNIS → SINISA (2023); SIM 2025 preliminar.
- **Capacidade é estoque, não fluxo.** Não some meses de `f_capacidade_rede`; não confunda leito cadastrado com leito disponível.
- **Internação conta AIH do SUS.** Não é pessoa única nem cobre a rede privada.
- **Clima é reanálise.** ERA5-Land por estatística zonal municipal, não estação meteorológica local.
- **Códigos municipais:** sistemas legados do DATASUS usam 6 dígitos (sem verificador); o ETL compatibiliza para o código IBGE de 7 dígitos de `d_localidade`.

## 7. Migração da v1 para a v2

| v1.0.1 | v2.0.0 |
| :--- | :--- |
| Somente dengue | Dengue, chikungunya e zika via `d_doenca` |
| `f_notificacao_dengue` (município × semana × perfil, com gestação dentro de `d_perfil`) | `f_notificacao_arbovirose` (+ raça/cor, gestação própria, prováveis/confirmados/graves) |
| Óbitos apenas da notificação | Óbitos da notificação **e** `f_obito_arbovirose` (SIM), separados |
| Sem internações nem capacidade | `f_internacao_arbovirose` (SIH) e `f_capacidade_rede` (CNES/e-Gestor) |
| `acs`/`ubs` como contagens em ponto flutuante | Taxas por 1.000 habitantes |
| IDHM/Gini dentro de `f_indicadores_municipais` | `f_contexto_censitario` própria (+ renda per capita, vulneráveis à pobreza) |
| `d_localidade` com `cidade`/`regional` | `municipio`, `regiao`, `regiao_saude`, `macrorregiao_saude`, latitude/longitude |
| Views `vw_dengue_*` | 6 data marts materializados `dm_*` |

## 8. Histórico de versões

### v2.0.0 — dezembro de 2026

- Expansão para as três arboviroses (dengue, chikungunya, zika) com `d_doenca`.
- Novas dimensões `d_raca_cor` e `d_gestacao`; `d_perfil` restrita a sexo × faixa etária.
- Novas fatos: óbitos SIM, internações SIH, capacidade da rede, população por perfil e contexto censitário.
- Medidas de classificação no SINAN: prováveis, confirmados, graves e óbitos da notificação.
- Unidades revistas: coberturas em percentual; ACS/UBS por mil habitantes.
- Seis data marts materializados e auditoria de completude/integridade no ETL.

### v1.0.1 — dezembro de 2026

- Fechamento documental da versão 1 (somente dengue). Sem alteração de dados, esquema ou ETL.

### v1.0.0 — 2026

- Primeira versão pública: dengue, clima ERA5-Land e indicadores municipais, 2010–2025.
