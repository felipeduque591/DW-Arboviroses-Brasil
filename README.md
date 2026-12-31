# DW Arboviroses Brasil

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25840046.svg)](https://doi.org/10.5281/zenodo.25840046)
[![Dados: CC BY 4.0](https://img.shields.io/badge/Dados-CC%20BY%204.0-lightgrey.svg)](https://creativecommons.org/licenses/by/4.0/)
[![Código: MIT](https://img.shields.io/badge/C%C3%B3digo-MIT-blue.svg)](LICENSE)
[![Tableau: Observatório das Arboviroses](https://img.shields.io/badge/Tableau-Observat%C3%B3rio%20das%20Arboviroses-E97627.svg)](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima)

> **Versão:** 2.0.1
> **Escopo:** dengue, chikungunya e zika · 5.571 municípios · 2010–2025
> **Modelo:** constelação de fatos em PostgreSQL — 6 dimensões conformadas, 8 tabelas fato, 6 *data marts* materializados
> **DOI da v2.0.1:** https://doi.org/10.5281/zenodo.25840046
> **DOI conceitual:** https://doi.org/10.5281/zenodo.24680131 (todas as versões)
> **Painel interativo:** [Observatório das Arboviroses no Brasil (2010–2025)](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima) no Tableau Public
>
> A v2.0.0 sucede o **DW Dengue Brasil** (v1.0.1, somente dengue, DOI [10.5281/zenodo.25534859](https://doi.org/10.5281/zenodo.25534859)) com esquema incompatível: três arboviroses, novas dimensões de raça/cor e gestação, óbitos do SIM, internações do SIH, capacidade da rede assistencial, população por perfil e contexto censitário próprio.

Pipeline **ETL ponta a ponta, modular e idempotente** que integra notificações (SINAN), mortalidade (SIM), internações e fluxo hospitalar (SIH/SUS), capacidade assistencial (CNES + e-Gestor APS), clima semanal (ERA5-Land via `brclim`), demografia por idade e sexo (IBGE/DATASUS), indicadores municipais anuais e contexto censitário, em um Data Warehouse multidimensional pronto para consultas analíticas (OLAP), painéis e aprendizado de máquina.

A documentação principal está dividida em quatro arquivos na raiz: este README (visão geral e reprodução), o [Dicionário de Dados](DICIONARIO_DE_DADOS.md) (tabelas, atributos, unidades e interpretação), as [Transformações do ETL](TRANSFORMACOES_ETL.md) (linhagem atributo por atributo: nome original na fonte → transformação → nome no DW) e o [Catálogo de KPIs](CATALOGO_KPIS.md) (17 indicadores calculados, com fórmula, numerador, denominador, fonte, unidade e cuidados de interpretação). O arquivo [`CITATION.cff`](CITATION.cff) traz os metadados de citação do repositório e do dataset.

A definição completa de tabelas, atributos, unidades, grãos e regras de interpretação está no [Dicionário de Dados](DICIONARIO_DE_DADOS.md).

[![Observatório das Arboviroses no Brasil (2010–2025) no Tableau Public](docs/preview_observatorio.png)](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima)

*Painel interativo da v2 — [Observatório das Arboviroses no Brasil (2010–2025)](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima): panorama municipal, clima e sazonalidade com mapas de calor, perfil demográfico e equidade, território e indicadores, rede assistencial e fluxos hospitalares, e página de KPIs com fórmulas explícitas. Construído a partir de oito views agregadas de apresentação (`sql/tableau_views.sql`), com as doenças como colunas de medida.*

---

## 1. Arquitetura e modelagem dimensional

### Dimensões conformadas

| Tabela | Grão / descrição | Linhas |
| :--- | :--- | ---: |
| `d_localidade` | Municípios do IBGE (7 dígitos) com região, região/macrorregião de saúde do SUS e centroides | 5.571 |
| `d_tempo` | Semanas epidemiológicas SINAN/CDC (domingo a sábado), 2010–2025 | 835 |
| `d_doenca` | Dengue (`A90`), chikungunya (`A92.0`), zika (`A92.8`) | 3 |
| `d_perfil` | Sexo (`M`/`F`/`I`) × 19 faixas etárias ordenadas | 57 |
| `d_raca_cor` | Branca, Preta, Amarela, Parda, Indígena, Ignorado | 6 |
| `d_gestacao` | Condição gestacional × trimestre (7 combinações válidas) | 7 |

### Tabelas fato

| Tabela | Grão | Principais medidas | Linhas |
| :--- | :--- | :--- | ---: |
| `f_notificacao_arbovirose` | Semana × residência × doença × perfil × raça/cor × gestação | Notificações, casos prováveis, confirmados, graves, óbitos da notificação | 13.909.889 |
| `f_obito_arbovirose` | Semana × residência × ocorrência × doença × perfil × raça/cor | Óbitos SIM por causa básica, óbitos em gestação/puerpério | 17.350 |
| `f_internacao_arbovirose` | Semana × residência × ocorrência × doença × perfil × raça/cor | Internações (AIH), óbitos hospitalares, dias de permanência/UTI, valor SUS | 847.100 |
| `f_capacidade_rede` | Ano × mês × município de ocorrência | Leitos SUS, leitos UTI, estabelecimentos, equipes APS | 1.069.206 |
| `f_clima` | Semana × município | Temperaturas média/mínima/máxima, precipitação, umidade relativa | 4.645.105 |
| `f_populacao` | Ano × município × perfil | População residente por sexo e faixa etária | 3.208.356 |
| `f_indicadores_municipais` | Ano × município | População, PIB per capita, saneamento, APS/ACS/UBS, despesa em saúde, mortalidade infantil | 89.121 |
| `f_contexto_censitario` | Ano de referência × município | IDHM, Gini, renda per capita, vulneráveis à pobreza (2010) | 5.564 |

### Data marts materializados

Pré-agregações indexadas para consumo analítico, atualizadas com `CALL refresh_all_marts();`:

| Mart | Uso principal | Linhas |
| :--- | :--- | ---: |
| `dm_panorama_anual_municipio` | Panorama anual por município e doença, com indicadores | 267.363 |
| `dm_perfil_demografico_anual` | Incidência por idade/sexo e pirâmides etárias | 9.625.068 |
| `dm_equidade_raca_gestacao` | Distribuição por raça/cor e gestação | 68.220 |
| `dm_semanal_clima_arbovirose` | Série semanal com clima, incluindo semanas de zero casos | 13.935.315 |
| `dm_fluxo_hospitalar_mensal` | Fluxo residência–ocorrência das internações | 227.149 |
| `dm_capacidade_assistencial` | Capacidade instalada mensal da rede | 1.069.206 |

### Decisões de modelagem que importam para quem usa

- **Dois sistemas de mortalidade, separados e nunca somados:** óbito da notificação (SINAN) e óbito por causa básica (SIM) vivem em fatos distintas, porque medem coisas diferentes e o SIM não tem trimestre gestacional comparável.
- **Residência × ocorrência** em óbitos e internações permite analisar fluxo hospitalar e deslocamento assistencial.
- **Coberturas em percentual; densidades por mil habitantes.** APS, água, esgoto, coleta de resíduos e população urbana são proporções (%); ACS e UBS são contagens normalizadas (por 1.000 hab.).
- **Capacidade é estoque mensal semiaditivo:** some municípios no mesmo mês, nunca some meses. Zero significa ausência registrada do recurso na competência.
- **`NULL` é indisponibilidade da fonte**, sem imputação — exceto a população interpolada de 2023 e a normalização de zeros da capacidade, ambas documentadas no dicionário.
- **Proveniência fica na documentação**, não em dimensões do DW publicado, para manter o modelo legível para pesquisadores e gestores.

---

## 2. Tecnologias utilizadas

- **Banco de dados:** PostgreSQL — DDL em `sql/schema.sql`, índices OLAP, *materialized views* e carga em lote via `COPY` e `ON CONFLICT DO UPDATE`.
- **Linguagem e ETL:** Python 3.13 e Jupyter Notebook ([`notebooks/etl_dw_arboviroses.ipynb`](notebooks/etl_dw_arboviroses.ipynb)), em 11 seções modulares com auditoria final.
- **Processamento:** `pandas`, `numpy`, `duckdb` (agregação climática semanal sobre Parquet) e `pyreaddbc`/`dbfread` (arquivos DBC do DATASUS).
- **Integração e coleta:** `SQLAlchemy`, `psycopg2-binary`, `python-dotenv`, `requests` e `beautifulsoup4` — APIs REST/OData, automação de formulários TabNet, FTP do DATASUS e downloads resumíveis.
- **Visualização:** Tableau Public — [Observatório das Arboviroses no Brasil (2010–2025)](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima) (v2), alimentado por views agregadas em `sql/tableau_views.sql` exportadas por `scripts/exportar_tableau.py`; o painel da v1, Observatório da Dengue, permanece publicado como retrato daquela versão.

---

## 3. Estrutura do repositório

```text
DW-Arboviroses-Brasil/
├── notebooks/
│   ├── etl_dw_arboviroses.ipynb    # Pipeline ETL completo e auditado
│   ├── reuso_duckdb.ipynb          # Reuso rápido em DuckDB a partir do Zenodo
│   ├── recriar_dw_zenodo.ipynb     # Reconstrução do DW em PostgreSQL a partir do Zenodo
│   └── validacao_externa.ipynb     # Reconciliação com fontes externas
├── sql/
│   ├── schema.sql                  # DDL v2: dimensões, fatos, índices e data marts
│   └── tableau_views.sql           # Views agregadas de apresentação do painel (opcional)
├── scripts/
│   ├── exportar_zenodo_v2.py       # Gera o pacote de depósito do Zenodo
│   ├── validar_pacote_zenodo.py    # Audita integridade do pacote gerado
│   └── exportar_tableau.py         # Exporta as views do painel em CSV (exports/tableau_v2/)
├── dados/
│   ├── auditoria/                  # Relatórios agregados de completude da carga
│   └── validacao/resultados/       # Resultados agregados da validação externa (CSV e JSON)
├── docs/
│   └── preview_observatorio.png    # Prévia do painel Observatório das Arboviroses (v2)
├── CATALOGO_KPIS.md                # KPIs calculados: fórmulas e interpretação
├── CITATION.cff                    # Metadados de citação do código e do dataset
├── DICIONARIO_DE_DADOS.md          # Tabelas, atributos, unidades e interpretação
├── TRANSFORMACOES_ETL.md           # Linhagem atributo por atributo do pipeline
├── requirements.txt                # Dependências Python com versões fixadas
├── .env.example                    # Modelo de configuração da conexão
├── .gitignore                      # Bloqueia .env, exports e dados brutos pesados
├── LICENSE                         # Licença MIT do código
└── README.md                       # Este arquivo
```

Os arquivos brutos e intermediários em `dados/` não são versionados no Git pelo volume. As exceções são os relatórios agregados de completude em `dados/auditoria/` e os resultados agregados da validação externa em `dados/validacao/resultados/`; as fontes baixadas para a validação ficam fora do repositório. Os dados consolidados são publicados no [Zenodo](https://doi.org/10.5281/zenodo.24680131).

---

## 4. Como reproduzir o projeto

### Pré-requisitos

- Python 3.13;
- PostgreSQL instalado e em execução;
- arquivos manuais indicados no passo 5 (SINAN, SNIS/SINISA e SIOPS não têm download automatizado estável).

### Passo a passo

1. **Clone o repositório:**

   ```bash
   git clone https://github.com/felipeduque591/DW-Arboviroses-Brasil.git
   cd DW-Arboviroses-Brasil
   ```

2. **Crie o ambiente virtual e instale as dependências:**

   ```bash
   python -m venv .venv
   ```

   No Windows (PowerShell): `.venv\Scripts\Activate.ps1`
   No Linux/macOS: `source .venv/bin/activate`

   ```bash
   pip install -r requirements.txt
   ```

3. **Crie o banco de dados vazio:**

   ```sql
   CREATE DATABASE dw_arboviroses;
   ```

4. **Configure a conexão:** copie `.env.example` para `.env` e informe a string local:

   ```dotenv
   DATABASE_URL=postgresql+psycopg2://usuario:senha@localhost:5432/dw_arboviroses
   ```

   O `.env` nunca deve ser versionado.

5. **Disponibilize as fontes manuais** nas pastas esperadas pelo notebook:

   | Fonte | Destino | Origem |
   | :--- | :--- | :--- |
   | SINAN (dengue, chikungunya, zika) | `dados/notificacoes/sinan/{dengue,chikungunya,zika}/` | [OpenDataSUS](https://opendatasus.saude.gov.br/) / DATASUS |
   | SNIS (≤2022) e SINISA (≥2023) | `dados/indicadores/snis/` e `dados/indicadores/sinisa/` | [Ministério das Cidades](https://www.gov.br/cidades/pt-br/acesso-a-informacao/acoes-e-programas/saneamento/sinisa) |
   | SIOPS (despesa em saúde) | `dados/indicadores/despesas/dados_SIOPS.csv` | [SIOPS/MS](https://www.gov.br/saude/pt-br/acesso-a-informacao/siops) |
   | Atlas Brasil Censo 2022 (opcional) | `dados/indicadores/atlas_censo/` | [Atlas do Desenvolvimento Humano](http://www.atlasbrasil.org.br/) |

   Todo o restante é automático: IBGE (localidades e SIDRA), regiões de saúde do SUS, ERA5-Land/`brclim` (Zenodo), TabNet/DATASUS (população, CNES, SIM infantil, SINASC, UBS, ACS), FTP do DATASUS (SIM, SIH e leitos UTI do CNES), API do e-Gestor AB/APS e Ipeadata (Atlas 2010).

6. **Execute o pipeline:** abra [`notebooks/etl_dw_arboviroses.ipynb`](notebooks/etl_dw_arboviroses.ipynb) e execute as células em ordem, da **Seção 0** (configuração) à **Seção 11** (data marts e auditoria). A Seção 1 aplica `sql/schema.sql`; a célula final imprime a auditoria de completude e integridade e salva os relatórios em `dados/auditoria/`.

> A carga completa é longa — o download e a conversão dos arquivos do SIH, em particular, levam horas na primeira execução. O pipeline é idempotente e pula arquivos já baixados/convertidos, então execuções seguintes são incrementais.

---

### Reuso rápido, sem rodar o ETL

Para consultar os dados publicados sem executar o pipeline completo, o repositório traz três notebooks em `notebooks/`:

- [`notebooks/reuso_duckdb.ipynb`](notebooks/reuso_duckdb.ipynb) — baixa do Zenodo apenas os arquivos que ainda não estiverem em `exports/` (reaproveitando os já presentes e conferindo os checksums), monta um banco DuckDB local com as 14 tabelas do núcleo, valida as contagens contra a auditoria baixada no próprio notebook e deixa a conexão pronta para consultas SQL que retornam DataFrames pandas. Não exige PostgreSQL e leva poucos minutos, incluindo o download.
- [`notebooks/recriar_dw_zenodo.ipynb`](notebooks/recriar_dw_zenodo.ipynb) — reconstrói o DW completo em PostgreSQL a partir do pacote publicado no Zenodo, atualiza os data marts e valida as contagens contra a auditoria do pacote.
- [`notebooks/validacao_externa.ipynb`](notebooks/validacao_externa.ipynb) — reconcilia o DW com InfoDengue, microdados SINAN reprocessados, SIM, SIH e e-SUS VS do Espírito Santo. Os resultados agregados versionados estão em [`dados/validacao/resultados/`](dados/validacao/resultados/).

As fórmulas dos indicadores usados no painel e nas consultas analíticas estão no [Catálogo de KPIs](CATALOGO_KPIS.md).

---

## 5. Exemplos de consulta analítica (SQL)

Incidência de casos prováveis de dengue por 100 mil habitantes, por UF, em 2024:

```sql
SELECT
    l.uf,
    SUM(f.qtd_casos_provaveis) AS casos_provaveis,
    SUM(i.populacao)           AS populacao,
    ROUND(SUM(f.qtd_casos_provaveis) * 100000.0 / SUM(i.populacao), 2)
        AS incidencia_100k
FROM f_notificacao_arbovirose f
JOIN d_tempo      t ON t.id_tempo = f.id_tempo
JOIN d_doenca     d ON d.id_doenca = f.id_doenca
JOIN d_localidade l ON l.id_localidade = f.id_localidade_residencia
JOIN f_indicadores_municipais i
  ON i.id_localidade = f.id_localidade_residencia AND i.ano = t.ano
WHERE t.ano = 2024 AND d.doenca = 'Dengue'
GROUP BY l.uf
ORDER BY incidencia_100k DESC;
```

Municípios que mais internam residentes de outros municípios (polos hospitalares), 2024:

```sql
SELECT
    lo.municipio AS polo, lo.uf,
    SUM(f.qtd_internacoes) AS internacoes_de_nao_residentes
FROM f_internacao_arbovirose f
JOIN d_tempo t ON t.id_tempo = f.id_tempo
JOIN d_localidade lo ON lo.id_localidade = f.id_localidade_ocorrencia
WHERE t.ano = 2024
  AND f.id_localidade_residencia <> f.id_localidade_ocorrencia
GROUP BY lo.municipio, lo.uf
ORDER BY internacoes_de_nao_residentes DESC
LIMIT 10;
```

---

## 6. Fontes de dados

| Domínio | Base / órgão | Coleta |
| :--- | :--- | :--- |
| Localidades e territorialização | IBGE (API de Localidades); Ministério da Saúde/OpenDataSUS (regiões e macrorregiões de saúde) | Automática |
| Centroides municipais | `kelvins/municipios-brasileiros` (GitHub) | Automática (cache) |
| Notificações | SINAN/DATASUS (dengue, chikungunya, zika) | Manual |
| Mortalidade | SIM/DATASUS (microdados DORES, FTP) | Automática |
| Internações | SIH/SUS (AIH reduzidas, FTP) | Automática |
| Capacidade hospitalar | CNES — TabNet (leitos SUS, estabelecimentos) e FTP (leitos UTI) | Automática |
| Atenção primária | e-Gestor AB/APS (cobertura e equipes); CNES (ACS CBO 515105, UBS) | Automática |
| Clima municipal | ERA5-Land, estatísticas zonais do projeto `brclim` (Zenodo) | Automática |
| População e PIB | IBGE/SIDRA; população por idade/sexo via TabNet MS/IBGE | Automática |
| Contexto censitário | Atlas do Desenvolvimento Humano via Ipeadata | Automática |
| Mortalidade infantil | SIM e SINASC via TabNet | Automática |
| Despesa em saúde | SIOPS/MS | Manual |
| Saneamento | SNIS (≤2022) e SINISA (≥2023), Ministério das Cidades | Manual |

Referência climática: Saldanha, R. et al. (2024). *Zonal statistics datasets of climate indicators for Brazilian municipalities*. Environmental Data Science. Comunidade `brclim` no Zenodo: https://zenodo.org/communities/brclim

### Limitações e quebras de série conhecidas

- **Chikungunya (~2014/2015) e zika (~2015/2016)** entram na série depois da dengue; ausência anterior não é zero comparável.
- **Espírito Santo (2020+):** migração das notificações para o e-SUS VS estadual, com sub-registro no SINAN nacional.
- **SIM 2025 é preliminar** e sujeito a revisão oficial.
- **Definições de caso confirmado e grave diferem por agravo**; gravidade é comparável sobretudo para dengue.
- **SIH conta AIH financiadas pelo SUS**, não pessoas únicas nem internações privadas.
- **Capacidade do CNES é cadastro**, não leito livre ou funcionante.
- **Classificação final do SINAN degrada ao longo da série:** a razão casos prováveis/notificações cai de 90,8% (2015) para 14,2% (2025) em zika e de 97,1% para 49,9% em chikungunya; para dengue, os descartados deixam de constar no microdado público a partir de 2022 (notificações = casos prováveis). Comparações temporais de casos prováveis devem considerar essa quebra, medida na validação externa.
- **Disponibilidade desigual dos indicadores anuais** (PIB com defasagem, saneamento com troca SNIS→SINISA em 2023, população urbana censitária). A completude medida está no [Dicionário de Dados](DICIONARIO_DE_DADOS.md#5-completude-medida-indicadores-e-capacidade).

---

## 7. Acesso aos dados, licenças e citação

Os dados consolidados são arquivados no **Zenodo** como novas versões do mesmo registro, preservando o acesso e a citação das versões anteriores:

- **v2.0.1:** https://doi.org/10.5281/zenodo.25840046
- **v2.0.0:** https://doi.org/10.5281/zenodo.25693044
- **DOI conceitual (sempre a versão mais recente):** https://doi.org/10.5281/zenodo.24680131
- **v1.0.1 (somente dengue):** https://doi.org/10.5281/zenodo.25534859
- **Painel da v2:** [Observatório das Arboviroses no Brasil (2010–2025) no Tableau Public](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima)
- **Painel da v1:** [Observatório da Dengue no Tableau Public](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatoriodaDengue/PanoramaEpidemiolgicodaDenguenoBrasil20102025)

### Licenças

- **Código-fonte e scripts:** [MIT](LICENSE).
- **Dados consolidados no Zenodo:** [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), com atribuição.

As licenças não alteram os termos das bases originais dos respectivos órgãos.

### Como citar

```bibtex
@dataset{santos_2026_dw_arboviroses,
  author    = {Santos, Felipe Duque dos},
  title     = {DW Arboviroses Brasil: Data Warehouse Multidimensional de Dengue,
               Chikungunya e Zika, Mortalidade, Internações, Capacidade
               Assistencial, Clima e Indicadores Municipais (2010--2025)},
  version   = {2.0.1},
  year      = {2026},
  publisher = {Zenodo},
  doi       = {10.5281/zenodo.25840046},
  url       = {https://doi.org/10.5281/zenodo.25840046}
}
```

---

## 8. Histórico de versões

### v2.0.1 — dezembro de 2026

- A `f_populacao` da v2.0.0 não continha as faixas Menor de 1 ano e 1 a 4: a consulta TabNet usava a faixa etária quinquenal (0–4 agrupado), que não casava com a dimensão e era descartada — cerca de 6% da população fora dos denominadores por perfil. Corrigido usando a faixa etária detalhada da mesma fonte, sem mudança de modelo: `f_populacao` passa a 3.208.356 linhas e a soma por perfil fecha com a população total municipal. Pacote regenerado, auditado e depositado no Zenodo (DOI 10.5281/zenodo.25840046).

### v2.0.0 — dezembro de 2026

- Escopo ampliado para dengue, chikungunya e zika (`d_doenca`), com esquema incompatível com a v1.
- Novas dimensões `d_raca_cor` e `d_gestacao`; `d_perfil` restrita a sexo × faixa etária.
- Novas fatos: óbitos do SIM, internações do SIH (com fluxo residência–ocorrência), capacidade mensal da rede, população por perfil e contexto censitário.
- Classificação SINAN completa: notificações, casos prováveis, confirmados, graves e óbitos da notificação.
- Unidades revistas: coberturas em percentual, ACS/UBS por mil habitantes, APS na métrica oficial do e-Gestor.
- Seis data marts materializados e auditoria de completude/integridade embutida no ETL.
- Notebook reorganizado em seções modulares, com fontes automáticas/manuais declaradas e dependências fixadas.
- Pacote publicado no Zenodo (DOI 10.5281/zenodo.25840046): Parquets do núcleo, DuckDB pronto para consulta, documentação, manifesto e checksums.
- Painel público da v2: [Observatório das Arboviroses no Brasil (2010–2025) no Tableau Public](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatriodasArbovirosesnoBrasil20102025/Clima), sobre oito views agregadas de apresentação (`sql/tableau_views.sql`).

### v1.0.1 — dezembro de 2026

- Fechamento documental da versão 1 (somente dengue): README e dicionário revisados, sem alteração de dados, esquema ou ETL. DOI: 10.5281/zenodo.25534859.
- Painel público da v1: [Observatório da Dengue no Tableau Public](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatoriodaDengue/PanoramaEpidemiolgicodaDenguenoBrasil20102025).

[![Tableau: Observatório da Dengue (v1)](https://img.shields.io/badge/Tableau-Observat%C3%B3rio%20da%20Dengue%20(v1)-E97627.svg)](https://public.tableau.com/app/profile/felipe.duque2260/viz/ObservatoriodaDengue/PanoramaEpidemiolgicodaDenguenoBrasil20102025)

### v1.0.0 — novembro de 2026

- Primeira versão pública do DW Dengue Brasil: dengue, clima ERA5-Land e indicadores municipais (2010–2025), com painel Observatório da Dengue no Tableau Public.
