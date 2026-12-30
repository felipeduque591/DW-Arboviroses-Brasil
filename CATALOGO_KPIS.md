# Catálogo de KPIs — DW Arboviroses Brasil v2.0.0

KPI, neste projeto, é sempre um **cálculo**: razão, taxa ou proporção
derivada de duas ou mais medidas, com fórmula explícita. Contagens
brutas (casos, óbitos, internações) e indicadores municipais de
contexto (saneamento, IDHM, cobertura APS, PIB per capita etc.) não
são KPIs e estão documentados no dicionário de dados, não aqui.

Regras gerais de cálculo:

- Toda taxa é `SUM(numerador) / SUM(denominador)` no nível exibido,
  nunca média de taxas municipais.
- Taxas sobre população em recortes de vários anos são **médias
  anuais**: o denominador é a soma da população dos anos selecionados.
  Com um único ano selecionado, a taxa é a daquele ano.
- Óbitos do SINAN (evolução da notificação) e óbitos do SIM (causa
  básica) são sistemas distintos e **nunca são somados**.
- Casos graves são comparáveis somente para dengue. Para
  chikungunya e zika, KPIs de gravidade exibem "não se aplica".
- Chikungunya (2014/15) e zika (2015/16) começam depois: ausência
  nos anos iniciais não é zero.
- Espírito Santo: sub-registro no SINAN nacional a partir de 2020
  (migração para o e-SUS VS estadual); KPIs de notificação do ES
  nesse período devem ser lidos com essa ressalva.

## 1. Incidência média anual de casos prováveis

- **Pergunta:** qual o risco de adoecer, por habitante, no recorte?
- **Fórmula:** `casos prováveis do período ÷ soma da população dos
  anos selecionados × 100.000`
- **Numerador:** `f_notificacao_arbovirose.qtd_casos_provaveis`
  (SINAN; todas as notificações exceto descartados)
- **Denominador:** `f_populacao.populacao` (IBGE), mesmo recorte
  territorial e temporal
- **Unidade:** casos por 100 mil habitantes ao ano
- **Referência Brasil 2010–2025, dengue:** 680,3/100 mil

## 2. Incidência média anual de casos confirmados

- **Fórmula:** `casos confirmados ÷ soma da população dos anos
  selecionados × 100.000`
- **Numerador:** `f_notificacao_arbovirose.qtd_casos_confirmados`
- **Cuidado:** critérios de confirmação diferem por agravo e por
  período; comparar confirmados entre doenças exige ressalva.

## 3. Taxa média anual de notificação

- **Fórmula:** `notificações ÷ soma da população dos anos
  selecionados × 100.000`
- **Numerador:** `f_notificacao_arbovirose.qtd_notificacoes`
- **Leitura:** mede pressão sobre a vigilância, incluindo descartados;
  difere da incidência, que exclui descartados.

## 4. Proporção de casos graves (somente dengue)

- **Pergunta:** que fração dos casos prováveis evolui para forma grave?
- **Fórmula:** `casos graves ÷ casos prováveis × 100`
- **Numerador/denominador:** `qtd_casos_graves` /
  `qtd_casos_provaveis` (SINAN)
- **Unidade:** %

## 5. Taxa média anual de mortalidade (SIM)

- **Pergunta:** qual o risco de morrer pela doença, por habitante?
- **Fórmula:** `óbitos SIM do período ÷ soma da população dos anos
  selecionados × 100.000`
- **Numerador:** `f_obito_arbovirose.qtd_obitos_sim` (SIM, causa
  básica A90 dengue, A92.0 chikungunya, A92.8 zika)
- **Cuidado:** óbitos de 2025 são preliminares. Mortalidade mede
  risco na população; não confundir com letalidade (risco entre
  doentes).

## 6. Mortalidade específica por faixa etária e sexo

- **Fórmula:** `óbitos SIM do recorte ÷ população do mesmo recorte
  × 100.000` (média anual, como no KPI 5)
- **Fontes:** `f_obito_arbovirose` × `f_populacao` por `d_perfil`
- **Cuidado:** a população por perfil só separa 0 a 4 anos em
  conjunto nas faixas mais finas; taxas abaixo de 5 anos são
  exibidas para a faixa conjunta 0 a 4 anos, sem rateio.

## 7. Participação proporcional por raça/cor

- **Fórmula:** `casos (ou graves, internações, óbitos) da raça/cor ÷
  total do recorte × 100`
- **Cuidado:** o DW não tem população por raça/cor, portanto isto
  **não** é taxa de incidência/mortalidade por raça/cor. É
  participação proporcional, sempre rotulada como tal, e deve ser
  lida junto com a completude (KPI 16).

## 8. Taxa de letalidade (SINAN)

- **Pergunta:** entre quem adoeceu, que fração morreu?
- **Fórmula:** `óbitos da notificação ÷ casos prováveis × 100`
- **Numerador:** `f_notificacao_arbovirose.qtd_obitos_notificacao`
  (evolução do caso notificado)
- **Unidade:** %

## 9. Letalidade em casos graves (somente dengue)

- **Fórmula:** `óbitos da notificação ÷ casos graves × 100`

## 10. Taxa média anual de internação

- **Fórmula:** `internações (AIH) ÷ soma da população dos anos
  selecionados × 100.000`
- **Numerador:** `f_internacao_arbovirose.qtd_internacoes` (SIH/SUS)
- **Cuidado:** conta AIH financiadas pelo SUS, não pessoas únicas
  nem internações da rede privada.

## 11. Letalidade hospitalar

- **Fórmula:** `óbitos hospitalares ÷ internações × 100`
- **Numerador:** `f_internacao_arbovirose.qtd_obitos_hospitalares`
  (desfecho da AIH)

## 12. Leitos por 10 mil habitantes

- **Fórmula:** `leitos ÷ população × 10.000`
- **Numerador:** `f_capacidade_rede.qtd_leitos_sus` ou
  `qtd_leitos_uti` (CNES), foto do mês (dezembro para foto anual)
- **Cuidado:** capacidade é estoque semiaditivo — somam-se
  municípios no mesmo mês, nunca meses. Leito cadastrado não é
  leito livre ou funcionante. Zero significa recurso ausente em
  competência existente.

## 13. Internações por 100 leitos

- **Pergunta:** quanta demanda cada leito recebe no mês?
- **Fórmula:** `internações recebidas no mês ÷ leitos × 100`
- **Fontes:** internações por município de ocorrência (SIH) e
  `f_capacidade_rede` no mesmo mês

## 14. Dias de UTI por leito de UTI

- **Fórmula:** `dias de UTI no mês ÷ leitos de UTI`
- **Leitura:** ocupação média implícita; valores próximos de 30
  indicam UTI cheia no mês.

## 15. Taxa de invasão hospitalar

- **Pergunta:** que fração das internações recebidas é de não
  residentes?
- **Fórmula:** `internações de não residentes ÷ internações
  recebidas × 100`
- **Fonte:** `dm_fluxo_hospitalar_mensal` (residência × ocorrência)

## 16. Deslocamento intermunicipal

- **Fórmula:** distância mediana residência–ocorrência (km),
  ponderada por internações, **somente fluxos intermunicipais**
  (residência ≠ ocorrência)
- **Fonte:** `dm_fluxo_hospitalar_mensal`, distância haversine entre
  centroides municipais
- **Referência dengue 2010–2025:** mediana de 27,2 km

## 17. Completude de raça/cor

- **Pergunta:** quanto do registro é utilizável para análise de
  equidade?
- **Fórmula:** `registros com raça/cor informada ÷ total de
  registros × 100`
- **Leitura:** KPI de qualidade do dado. Categorias ignoradas são
  exibidas, nunca escondidas; completude baixa limita qualquer
  leitura do KPI 7.

## O que não é KPI

Contagens brutas e indicadores de contexto municipal — abastecimento
de água, esgoto, coleta de resíduos, população urbana, cobertura APS
(%), ACS e UBS por mil habitantes, IDHM e Gini (2010), PIB per
capita, despesa em saúde por habitante, mortalidade infantil — são
medidas e indicadores documentados no `DICIONARIO_DE_DADOS.md`. Eles
entram nas análises como contexto e denominador potencial, não como
indicadores-chave de desempenho do fenômeno.
