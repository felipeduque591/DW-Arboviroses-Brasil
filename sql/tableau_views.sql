-- =============================================================================
-- VIEWS PARA TABLEAU PUBLIC — DW Arboviroses Brasil (v2.0.0)
-- =============================================================================
-- Camada de apresentação opcional, separada do schema.sql publicado.
-- Pré-requisito: marts populadas (CALL refresh_all_marts();).
--
-- PRINCÍPIO CENTRAL: doença é COLUNA, não linha. Pivotar as três
-- arboviroses elimina a repetição de clima, população e indicadores
-- entre doenças e devolve ~5 milhões de linhas ao orçamento — é o que
-- permite clima semanal municipal e perfil municipal com sexo.
--
-- Cobertura por fato:
-- * f_notificacao: semanal municipal (clima), panorama anual, perfil
--   municipal/UF, equidade municipal (raça/cor e gestação).
-- * f_obito: panorama, perfil, semanal, equidade e fluxo residência ->
--   ocorrência anual. Óbitos SINAN e SIM nunca somados.
-- * f_internacao: panorama, perfil, semanal, equidade e fluxo mensal.
-- * f_capacidade_rede: mensal municipal completa (estoque semiaditivo:
--   somar municípios no mês, nunca somar meses; foto anual = filtrar
--   dezembro; UF = agregar municípios).
-- * f_clima: semanal municipal, uma vez por linha, com população do ano
--   para média ponderada ao agregar para UF/região no Tableau.
-- * f_populacao: denominadores no perfil municipal (Faixa SINAN x sexo)
--   e no perfil UF (quinquenal x sexo), deduplicados do cruzamento com
--   doença antes de qualquer soma.
-- * f_indicadores + f_contexto_censitario: panorama anual, uma vez por
--   município-ano (sem repetição por doença).
--
-- Orçamento estimado: ~9,8 milhões de linhas (limite 15 mi/workbook),
-- reservando ~5,2 mi para a camada de vigilância da v3.
-- Código IBGE como texto. Um extrato desnormalizado por view.
-- =============================================================================

-- 1. Panorama anual municipal: indicadores uma vez, doenças em colunas
CREATE OR REPLACE VIEW vw_tab_panorama_anual AS
SELECT
    ano, id_localidade, cod_ibge::TEXT AS cod_ibge, municipio, uf, regiao,
    regiao_saude, macrorregiao_saude, latitude, longitude,
    populacao, pib_per_capita, despesa_saude, abast_agua, esgoto,
    coleta_residuos, aps, acs, ubs, mortalidade_infantil,
    populacao_urbana, ano_censo, idhm, indice_gini, renda_per_capita,
    vulneraveis_pobreza,
    COALESCE(SUM(qtd_notificacoes) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_notificacoes_dengue,
    COALESCE(SUM(qtd_notificacoes) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_notificacoes_chikungunya,
    COALESCE(SUM(qtd_notificacoes) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_notificacoes_zika,
    COALESCE(SUM(qtd_casos_provaveis) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_casos_provaveis_dengue,
    COALESCE(SUM(qtd_casos_provaveis) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_casos_provaveis_chikungunya,
    COALESCE(SUM(qtd_casos_provaveis) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_casos_provaveis_zika,
    COALESCE(SUM(qtd_casos_confirmados) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_casos_confirmados_dengue,
    COALESCE(SUM(qtd_casos_confirmados) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_casos_confirmados_chikungunya,
    COALESCE(SUM(qtd_casos_confirmados) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_casos_confirmados_zika,
    COALESCE(SUM(qtd_casos_graves) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_casos_graves_dengue,
    COALESCE(SUM(qtd_casos_graves) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_casos_graves_chikungunya,
    COALESCE(SUM(qtd_casos_graves) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_casos_graves_zika,
    COALESCE(SUM(qtd_obitos_notificacao) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_obitos_notificacao_dengue,
    COALESCE(SUM(qtd_obitos_notificacao) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_obitos_notificacao_chikungunya,
    COALESCE(SUM(qtd_obitos_notificacao) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_obitos_notificacao_zika,
    COALESCE(SUM(qtd_obitos_sim) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_obitos_sim_dengue,
    COALESCE(SUM(qtd_obitos_sim) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_chikungunya,
    COALESCE(SUM(qtd_obitos_sim) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_obitos_sim_zika,
    COALESCE(SUM(qtd_obitos_gestacao) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_obitos_gestacao_dengue,
    COALESCE(SUM(qtd_obitos_gestacao) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_obitos_gestacao_chikungunya,
    COALESCE(SUM(qtd_obitos_gestacao) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_obitos_gestacao_zika,
    COALESCE(SUM(qtd_internacoes) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_internacoes_dengue,
    COALESCE(SUM(qtd_internacoes) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_internacoes_chikungunya,
    COALESCE(SUM(qtd_internacoes) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_internacoes_zika,
    COALESCE(SUM(qtd_obitos_hospitalares) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_obitos_hospitalares_dengue,
    COALESCE(SUM(qtd_obitos_hospitalares) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_obitos_hospitalares_chikungunya,
    COALESCE(SUM(qtd_obitos_hospitalares) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_obitos_hospitalares_zika,
    COALESCE(SUM(dias_permanencia) FILTER (WHERE doenca = 'Dengue'), 0) AS dias_permanencia_dengue,
    COALESCE(SUM(dias_permanencia) FILTER (WHERE doenca = 'Chikungunya'), 0) AS dias_permanencia_chikungunya,
    COALESCE(SUM(dias_permanencia) FILTER (WHERE doenca = 'Zika'), 0) AS dias_permanencia_zika,
    COALESCE(SUM(dias_uti) FILTER (WHERE doenca = 'Dengue'), 0) AS dias_uti_dengue,
    COALESCE(SUM(dias_uti) FILTER (WHERE doenca = 'Chikungunya'), 0) AS dias_uti_chikungunya,
    COALESCE(SUM(dias_uti) FILTER (WHERE doenca = 'Zika'), 0) AS dias_uti_zika,
    COALESCE(SUM(valor_sus) FILTER (WHERE doenca = 'Dengue'), 0) AS valor_sus_dengue,
    COALESCE(SUM(valor_sus) FILTER (WHERE doenca = 'Chikungunya'), 0) AS valor_sus_chikungunya,
    COALESCE(SUM(valor_sus) FILTER (WHERE doenca = 'Zika'), 0) AS valor_sus_zika,
    MAX(incidencia_100k) FILTER (WHERE doenca = 'Dengue') AS incidencia_100k_dengue,
    MAX(incidencia_100k) FILTER (WHERE doenca = 'Chikungunya') AS incidencia_100k_chikungunya,
    MAX(incidencia_100k) FILTER (WHERE doenca = 'Zika') AS incidencia_100k_zika,
    MAX(notificacao_100k) FILTER (WHERE doenca = 'Dengue') AS notificacao_100k_dengue,
    MAX(notificacao_100k) FILTER (WHERE doenca = 'Chikungunya') AS notificacao_100k_chikungunya,
    MAX(notificacao_100k) FILTER (WHERE doenca = 'Zika') AS notificacao_100k_zika,
    MAX(internacao_100k) FILTER (WHERE doenca = 'Dengue') AS internacao_100k_dengue,
    MAX(internacao_100k) FILTER (WHERE doenca = 'Chikungunya') AS internacao_100k_chikungunya,
    MAX(internacao_100k) FILTER (WHERE doenca = 'Zika') AS internacao_100k_zika,
    MAX(mortalidade_sim_100k) FILTER (WHERE doenca = 'Dengue') AS mortalidade_sim_100k_dengue,
    MAX(mortalidade_sim_100k) FILTER (WHERE doenca = 'Chikungunya') AS mortalidade_sim_100k_chikungunya,
    MAX(mortalidade_sim_100k) FILTER (WHERE doenca = 'Zika') AS mortalidade_sim_100k_zika,
    MAX(letalidade_notif) FILTER (WHERE doenca = 'Dengue') AS letalidade_notif_dengue,
    MAX(letalidade_notif) FILTER (WHERE doenca = 'Chikungunya') AS letalidade_notif_chikungunya,
    MAX(letalidade_notif) FILTER (WHERE doenca = 'Zika') AS letalidade_notif_zika,
    MAX(letalidade_hosp) FILTER (WHERE doenca = 'Dengue') AS letalidade_hosp_dengue,
    MAX(letalidade_hosp) FILTER (WHERE doenca = 'Chikungunya') AS letalidade_hosp_chikungunya,
    MAX(letalidade_hosp) FILTER (WHERE doenca = 'Zika') AS letalidade_hosp_zika
FROM dm_panorama_anual_municipio
GROUP BY ano, id_localidade, cod_ibge, municipio, uf, regiao, regiao_saude,
    macrorregiao_saude, latitude, longitude, populacao, pib_per_capita,
    despesa_saude, abast_agua, esgoto, coleta_residuos, aps, acs, ubs,
    mortalidade_infantil, populacao_urbana, ano_censo, idhm, indice_gini,
    renda_per_capita, vulneraveis_pobreza;

-- 2. Série semanal municipal com clima: a análise clima x casos com
--    defasagem no grão em que ela acontece. Clima uma vez por linha.
CREATE OR REPLACE VIEW vw_tab_semanal_municipio AS
WITH pop_mun_ano AS (
    SELECT ano, id_localidade, SUM(populacao) AS populacao_ano
    FROM f_populacao GROUP BY ano, id_localidade
)
SELECT
    s.id_tempo, s.data_semana, s.ano, s.mes, s.semana_epidemiologica,
    s.trimestre, s.estacao, s.id_localidade, s.cod_ibge::TEXT AS cod_ibge,
    s.municipio, s.uf, s.regiao, s.regiao_saude,
    MAX(s.temperatura_media)  AS temperatura_media,
    MAX(s.temperatura_minima) AS temperatura_minima,
    MAX(s.temperatura_maxima) AS temperatura_maxima,
    MAX(s.precipitacao)       AS precipitacao,
    MAX(s.umidade_relativa)   AS umidade_relativa,
    MAX(p.populacao_ano)      AS populacao_ano,
    COALESCE(SUM(s.qtd_notificacoes) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_notificacoes_dengue,
    COALESCE(SUM(s.qtd_notificacoes) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_notificacoes_chikungunya,
    COALESCE(SUM(s.qtd_notificacoes) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_notificacoes_zika,
    COALESCE(SUM(s.qtd_casos_provaveis) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_casos_provaveis_dengue,
    COALESCE(SUM(s.qtd_casos_provaveis) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_casos_provaveis_chikungunya,
    COALESCE(SUM(s.qtd_casos_provaveis) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_casos_provaveis_zika,
    COALESCE(SUM(s.qtd_casos_confirmados) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_casos_confirmados_dengue,
    COALESCE(SUM(s.qtd_casos_confirmados) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_casos_confirmados_chikungunya,
    COALESCE(SUM(s.qtd_casos_confirmados) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_casos_confirmados_zika,
    COALESCE(SUM(s.qtd_casos_graves) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_casos_graves_dengue,
    COALESCE(SUM(s.qtd_casos_graves) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_casos_graves_chikungunya,
    COALESCE(SUM(s.qtd_casos_graves) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_casos_graves_zika,
    COALESCE(SUM(s.qtd_obitos_notificacao) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_obitos_notificacao_dengue,
    COALESCE(SUM(s.qtd_obitos_notificacao) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_obitos_notificacao_chikungunya,
    COALESCE(SUM(s.qtd_obitos_notificacao) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_obitos_notificacao_zika,
    COALESCE(SUM(s.qtd_internacoes) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_internacoes_dengue,
    COALESCE(SUM(s.qtd_internacoes) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_internacoes_chikungunya,
    COALESCE(SUM(s.qtd_internacoes) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_internacoes_zika,
    COALESCE(SUM(s.qtd_obitos_sim) FILTER (WHERE s.doenca = 'Dengue'), 0) AS qtd_obitos_sim_dengue,
    COALESCE(SUM(s.qtd_obitos_sim) FILTER (WHERE s.doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_chikungunya,
    COALESCE(SUM(s.qtd_obitos_sim) FILTER (WHERE s.doenca = 'Zika'), 0) AS qtd_obitos_sim_zika
FROM dm_semanal_clima_arbovirose s
LEFT JOIN pop_mun_ano p
  ON p.ano = s.ano AND p.id_localidade = s.id_localidade
GROUP BY s.id_tempo, s.data_semana, s.ano, s.mes, s.semana_epidemiologica,
    s.trimestre, s.estacao, s.id_localidade, s.cod_ibge, s.municipio,
    s.uf, s.regiao, s.regiao_saude;

-- 3. Perfil municipal anual: Faixa Etária SINAN x sexo, doenças em colunas
CREATE OR REPLACE VIEW vw_tab_perfil_municipal AS
WITH base AS (
    SELECT ano, id_localidade, cod_ibge, municipio, uf, regiao,
        regiao_saude, doenca, id_perfil, sexo, populacao,
        CASE WHEN ordem_faixa = 1 THEN 'Menor de 1 ano'
             WHEN ordem_faixa = 2 THEN '1 a 4'
             WHEN ordem_faixa = 3 THEN '5 a 9'
             WHEN ordem_faixa = 4 THEN '10 a 14'
             WHEN ordem_faixa = 5 THEN '15 a 19'
             WHEN ordem_faixa BETWEEN 6 AND 9 THEN '20 a 39'
             WHEN ordem_faixa BETWEEN 10 AND 13 THEN '40 a 59'
             WHEN ordem_faixa = 14 THEN '60 a 64'
             WHEN ordem_faixa = 15 THEN '65 a 69'
             WHEN ordem_faixa IN (16,17) THEN '70 a 79'
             WHEN ordem_faixa = 18 THEN '80 e mais'
             ELSE 'Ignorado' END AS faixa_etaria_sinan,
        CASE WHEN ordem_faixa = 1 THEN 1 WHEN ordem_faixa = 2 THEN 2
             WHEN ordem_faixa = 3 THEN 3 WHEN ordem_faixa = 4 THEN 4
             WHEN ordem_faixa = 5 THEN 5
             WHEN ordem_faixa BETWEEN 6 AND 9 THEN 6
             WHEN ordem_faixa BETWEEN 10 AND 13 THEN 7
             WHEN ordem_faixa = 14 THEN 8 WHEN ordem_faixa = 15 THEN 9
             WHEN ordem_faixa IN (16,17) THEN 10
             WHEN ordem_faixa = 18 THEN 11 ELSE 99 END AS ordem_faixa_sinan,
        qtd_notificacoes, qtd_casos_provaveis, qtd_casos_graves,
        qtd_obitos_notificacao, qtd_obitos_sim, qtd_internacoes,
        qtd_obitos_hospitalares
    FROM dm_perfil_demografico_anual
),
pop AS (
    SELECT ano, id_localidade, sexo, faixa_etaria_sinan,
           SUM(populacao) AS populacao
    FROM (SELECT DISTINCT ano, id_localidade, id_perfil, sexo,
                 faixa_etaria_sinan, populacao FROM base) u
    GROUP BY ano, id_localidade, sexo, faixa_etaria_sinan
)
SELECT
    b.ano, b.id_localidade, b.cod_ibge::TEXT AS cod_ibge, b.municipio,
    b.uf, b.regiao, b.regiao_saude, b.sexo, b.faixa_etaria_sinan,
    b.ordem_faixa_sinan, p.populacao,
    COALESCE(SUM(b.qtd_notificacoes) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_notificacoes_dengue,
    COALESCE(SUM(b.qtd_notificacoes) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_notificacoes_chikungunya,
    COALESCE(SUM(b.qtd_notificacoes) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_notificacoes_zika,
    COALESCE(SUM(b.qtd_casos_provaveis) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_casos_provaveis_dengue,
    COALESCE(SUM(b.qtd_casos_provaveis) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_casos_provaveis_chikungunya,
    COALESCE(SUM(b.qtd_casos_provaveis) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_casos_provaveis_zika,
    COALESCE(SUM(b.qtd_casos_graves) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_casos_graves_dengue,
    COALESCE(SUM(b.qtd_casos_graves) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_casos_graves_chikungunya,
    COALESCE(SUM(b.qtd_casos_graves) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_casos_graves_zika,
    COALESCE(SUM(b.qtd_obitos_notificacao) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_obitos_notificacao_dengue,
    COALESCE(SUM(b.qtd_obitos_notificacao) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_obitos_notificacao_chikungunya,
    COALESCE(SUM(b.qtd_obitos_notificacao) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_obitos_notificacao_zika,
    COALESCE(SUM(b.qtd_obitos_sim) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_obitos_sim_dengue,
    COALESCE(SUM(b.qtd_obitos_sim) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_chikungunya,
    COALESCE(SUM(b.qtd_obitos_sim) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_obitos_sim_zika,
    COALESCE(SUM(b.qtd_internacoes) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_internacoes_dengue,
    COALESCE(SUM(b.qtd_internacoes) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_internacoes_chikungunya,
    COALESCE(SUM(b.qtd_internacoes) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_internacoes_zika,
    COALESCE(SUM(b.qtd_obitos_hospitalares) FILTER (WHERE b.doenca = 'Dengue'), 0) AS qtd_obitos_hospitalares_dengue,
    COALESCE(SUM(b.qtd_obitos_hospitalares) FILTER (WHERE b.doenca = 'Chikungunya'), 0) AS qtd_obitos_hospitalares_chikungunya,
    COALESCE(SUM(b.qtd_obitos_hospitalares) FILTER (WHERE b.doenca = 'Zika'), 0) AS qtd_obitos_hospitalares_zika
FROM base b
LEFT JOIN pop p
  ON p.ano = b.ano AND p.id_localidade = b.id_localidade
 AND p.sexo = b.sexo AND p.faixa_etaria_sinan = b.faixa_etaria_sinan
GROUP BY b.ano, b.id_localidade, b.cod_ibge, b.municipio, b.uf, b.regiao,
    b.regiao_saude, b.sexo, b.faixa_etaria_sinan, b.ordem_faixa_sinan,
    p.populacao;

-- 4. Perfil UF anual: quinquenal completo x sexo, doenças em colunas
CREATE OR REPLACE VIEW vw_tab_perfil_uf AS
WITH pop AS (
    SELECT ano, uf, regiao, id_perfil, sexo, faixa_etaria, ordem_faixa,
           SUM(populacao) AS populacao
    FROM (SELECT DISTINCT ano, id_localidade, uf, regiao, id_perfil, sexo,
                 faixa_etaria, ordem_faixa, populacao
          FROM dm_perfil_demografico_anual) u
    GROUP BY ano, uf, regiao, id_perfil, sexo, faixa_etaria, ordem_faixa
),
epidem AS (
    SELECT ano, uf, regiao, doenca, id_perfil, sexo, faixa_etaria,
           ordem_faixa,
           SUM(qtd_notificacoes) AS qtd_notificacoes,
           SUM(qtd_casos_provaveis) AS qtd_casos_provaveis,
           SUM(qtd_casos_graves) AS qtd_casos_graves,
           SUM(qtd_obitos_notificacao) AS qtd_obitos_notificacao,
           SUM(qtd_obitos_sim) AS qtd_obitos_sim,
           SUM(qtd_internacoes) AS qtd_internacoes,
           SUM(qtd_obitos_hospitalares) AS qtd_obitos_hospitalares
    FROM dm_perfil_demografico_anual
    GROUP BY ano, uf, regiao, doenca, id_perfil, sexo, faixa_etaria,
             ordem_faixa
)
SELECT
    e.ano, e.uf, e.regiao, e.sexo, e.faixa_etaria, e.ordem_faixa,
    p.populacao,
    COALESCE(SUM(e.qtd_notificacoes) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_notificacoes_dengue,
    COALESCE(SUM(e.qtd_notificacoes) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_notificacoes_chikungunya,
    COALESCE(SUM(e.qtd_notificacoes) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_notificacoes_zika,
    COALESCE(SUM(e.qtd_casos_provaveis) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_casos_provaveis_dengue,
    COALESCE(SUM(e.qtd_casos_provaveis) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_casos_provaveis_chikungunya,
    COALESCE(SUM(e.qtd_casos_provaveis) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_casos_provaveis_zika,
    COALESCE(SUM(e.qtd_casos_graves) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_casos_graves_dengue,
    COALESCE(SUM(e.qtd_casos_graves) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_casos_graves_chikungunya,
    COALESCE(SUM(e.qtd_casos_graves) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_casos_graves_zika,
    COALESCE(SUM(e.qtd_obitos_notificacao) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_obitos_notificacao_dengue,
    COALESCE(SUM(e.qtd_obitos_notificacao) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_obitos_notificacao_chikungunya,
    COALESCE(SUM(e.qtd_obitos_notificacao) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_obitos_notificacao_zika,
    COALESCE(SUM(e.qtd_obitos_sim) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_obitos_sim_dengue,
    COALESCE(SUM(e.qtd_obitos_sim) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_chikungunya,
    COALESCE(SUM(e.qtd_obitos_sim) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_obitos_sim_zika,
    COALESCE(SUM(e.qtd_internacoes) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_internacoes_dengue,
    COALESCE(SUM(e.qtd_internacoes) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_internacoes_chikungunya,
    COALESCE(SUM(e.qtd_internacoes) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_internacoes_zika,
    COALESCE(SUM(e.qtd_obitos_hospitalares) FILTER (WHERE e.doenca = 'Dengue'), 0) AS qtd_obitos_hospitalares_dengue,
    COALESCE(SUM(e.qtd_obitos_hospitalares) FILTER (WHERE e.doenca = 'Chikungunya'), 0) AS qtd_obitos_hospitalares_chikungunya,
    COALESCE(SUM(e.qtd_obitos_hospitalares) FILTER (WHERE e.doenca = 'Zika'), 0) AS qtd_obitos_hospitalares_zika
FROM epidem e
LEFT JOIN pop p
  ON p.ano = e.ano AND p.uf = e.uf AND p.id_perfil = e.id_perfil
GROUP BY e.ano, e.uf, e.regiao, e.sexo, e.faixa_etaria, e.ordem_faixa,
    p.populacao;

-- 5. Equidade municipal anual: raça/cor, gestação como medidas,
--    doenças em colunas. Grade completa ano x município x raça/cor.
CREATE OR REPLACE VIEW vw_tab_equidade_municipal AS
WITH grade AS (
    SELECT a.ano, l.id_localidade, l.cod_ibge, l.municipio, l.uf,
           l.regiao, l.regiao_saude, l.macrorregiao_saude,
           r.id_raca_cor, r.raca_cor
    FROM generate_series(2010, 2025) AS a(ano)
    CROSS JOIN d_localidade l
    CROSS JOIN d_raca_cor r
),
notif AS (
    SELECT t.ano, f.id_localidade_residencia AS id_localidade,
           f.id_raca_cor, d.doenca,
           SUM(f.qtd_notificacoes) AS qtd_notificacoes,
           SUM(f.qtd_casos_provaveis) AS qtd_casos_provaveis,
           SUM(f.qtd_casos_graves) AS qtd_casos_graves,
           SUM(f.qtd_obitos_notificacao) AS qtd_obitos_notificacao,
           SUM(f.qtd_casos_provaveis) FILTER (WHERE g.condicao_gestacao = 'S')
               AS qtd_gestantes,
           SUM(f.qtd_casos_graves) FILTER (WHERE g.condicao_gestacao = 'S')
               AS qtd_graves_gestantes,
           SUM(f.qtd_obitos_notificacao) FILTER (WHERE g.condicao_gestacao = 'S')
               AS qtd_obitos_notif_gestantes,
           SUM(f.qtd_casos_provaveis) FILTER (WHERE g.trimestre_gestacao = '1')
               AS qtd_gestantes_1tri,
           SUM(f.qtd_casos_provaveis) FILTER (WHERE g.trimestre_gestacao = '2')
               AS qtd_gestantes_2tri,
           SUM(f.qtd_casos_provaveis) FILTER (WHERE g.trimestre_gestacao = '3')
               AS qtd_gestantes_3tri
    FROM f_notificacao_arbovirose f
    JOIN d_tempo t ON t.id_tempo = f.id_tempo
    JOIN d_doenca d ON d.id_doenca = f.id_doenca
    JOIN d_gestacao g ON g.id_gestacao = f.id_gestacao
    GROUP BY t.ano, f.id_localidade_residencia, f.id_raca_cor, d.doenca
),
obito AS (
    SELECT t.ano, f.id_localidade_residencia AS id_localidade,
           f.id_raca_cor, d.doenca,
           SUM(f.qtd_obitos_sim) AS qtd_obitos_sim,
           SUM(f.qtd_obitos_gestacao) AS qtd_obitos_sim_gestacao
    FROM f_obito_arbovirose f
    JOIN d_tempo t ON t.id_tempo = f.id_tempo
    JOIN d_doenca d ON d.id_doenca = f.id_doenca
    GROUP BY t.ano, f.id_localidade_residencia, f.id_raca_cor, d.doenca
),
intern AS (
    SELECT t.ano, f.id_localidade_residencia AS id_localidade,
           f.id_raca_cor, d.doenca,
           SUM(f.qtd_internacoes) AS qtd_internacoes,
           SUM(f.qtd_obitos_hospitalares) AS qtd_obitos_hospitalares,
           SUM(f.dias_uti) AS dias_uti
    FROM f_internacao_arbovirose f
    JOIN d_tempo t ON t.id_tempo = f.id_tempo
    JOIN d_doenca d ON d.id_doenca = f.id_doenca
    GROUP BY t.ano, f.id_localidade_residencia, f.id_raca_cor, d.doenca
),
tudo AS (
    SELECT ano, id_localidade, id_raca_cor, doenca,
           qtd_notificacoes, qtd_casos_provaveis, qtd_casos_graves,
           qtd_obitos_notificacao, qtd_gestantes, qtd_graves_gestantes,
           qtd_obitos_notif_gestantes, qtd_gestantes_1tri,
           qtd_gestantes_2tri, qtd_gestantes_3tri,
           NULL::BIGINT AS qtd_obitos_sim,
           NULL::BIGINT AS qtd_obitos_sim_gestacao,
           NULL::BIGINT AS qtd_internacoes,
           NULL::BIGINT AS qtd_obitos_hospitalares,
           NULL::BIGINT AS dias_uti
    FROM notif
    UNION ALL
    SELECT ano, id_localidade, id_raca_cor, doenca,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL,
           qtd_obitos_sim, qtd_obitos_sim_gestacao, NULL, NULL, NULL
    FROM obito
    UNION ALL
    SELECT ano, id_localidade, id_raca_cor, doenca,
           NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL,
           NULL, NULL, qtd_internacoes, qtd_obitos_hospitalares, dias_uti
    FROM intern
)
SELECT
    g.ano, g.id_localidade, g.cod_ibge::TEXT AS cod_ibge, g.municipio,
    g.uf, g.regiao, g.regiao_saude, g.macrorregiao_saude,
    g.id_raca_cor, g.raca_cor,
    COALESCE(SUM(t.qtd_notificacoes) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_notificacoes_dengue,
    COALESCE(SUM(t.qtd_notificacoes) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_notificacoes_chikungunya,
    COALESCE(SUM(t.qtd_notificacoes) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_notificacoes_zika,
    COALESCE(SUM(t.qtd_casos_provaveis) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_casos_provaveis_dengue,
    COALESCE(SUM(t.qtd_casos_provaveis) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_casos_provaveis_chikungunya,
    COALESCE(SUM(t.qtd_casos_provaveis) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_casos_provaveis_zika,
    COALESCE(SUM(t.qtd_casos_graves) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_casos_graves_dengue,
    COALESCE(SUM(t.qtd_casos_graves) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_casos_graves_chikungunya,
    COALESCE(SUM(t.qtd_casos_graves) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_casos_graves_zika,
    COALESCE(SUM(t.qtd_obitos_notificacao) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_obitos_notificacao_dengue,
    COALESCE(SUM(t.qtd_obitos_notificacao) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_obitos_notificacao_chikungunya,
    COALESCE(SUM(t.qtd_obitos_notificacao) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_obitos_notificacao_zika,
    COALESCE(SUM(t.qtd_gestantes) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_gestantes_dengue,
    COALESCE(SUM(t.qtd_gestantes) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_gestantes_chikungunya,
    COALESCE(SUM(t.qtd_gestantes) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_gestantes_zika,
    COALESCE(SUM(t.qtd_graves_gestantes) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_graves_gestantes_dengue,
    COALESCE(SUM(t.qtd_graves_gestantes) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_graves_gestantes_chikungunya,
    COALESCE(SUM(t.qtd_graves_gestantes) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_graves_gestantes_zika,
    COALESCE(SUM(t.qtd_obitos_notif_gestantes) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_obitos_notif_gestantes_dengue,
    COALESCE(SUM(t.qtd_obitos_notif_gestantes) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_obitos_notif_gestantes_chikungunya,
    COALESCE(SUM(t.qtd_obitos_notif_gestantes) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_obitos_notif_gestantes_zika,
    COALESCE(SUM(t.qtd_gestantes_1tri) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_gestantes_1tri_dengue,
    COALESCE(SUM(t.qtd_gestantes_1tri) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_gestantes_1tri_chikungunya,
    COALESCE(SUM(t.qtd_gestantes_1tri) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_gestantes_1tri_zika,
    COALESCE(SUM(t.qtd_gestantes_2tri) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_gestantes_2tri_dengue,
    COALESCE(SUM(t.qtd_gestantes_2tri) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_gestantes_2tri_chikungunya,
    COALESCE(SUM(t.qtd_gestantes_2tri) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_gestantes_2tri_zika,
    COALESCE(SUM(t.qtd_gestantes_3tri) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_gestantes_3tri_dengue,
    COALESCE(SUM(t.qtd_gestantes_3tri) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_gestantes_3tri_chikungunya,
    COALESCE(SUM(t.qtd_gestantes_3tri) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_gestantes_3tri_zika,
    COALESCE(SUM(t.qtd_obitos_sim) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_obitos_sim_dengue,
    COALESCE(SUM(t.qtd_obitos_sim) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_chikungunya,
    COALESCE(SUM(t.qtd_obitos_sim) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_obitos_sim_zika,
    COALESCE(SUM(t.qtd_obitos_sim_gestacao) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_obitos_sim_gestacao_dengue,
    COALESCE(SUM(t.qtd_obitos_sim_gestacao) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_gestacao_chikungunya,
    COALESCE(SUM(t.qtd_obitos_sim_gestacao) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_obitos_sim_gestacao_zika,
    COALESCE(SUM(t.qtd_internacoes) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_internacoes_dengue,
    COALESCE(SUM(t.qtd_internacoes) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_internacoes_chikungunya,
    COALESCE(SUM(t.qtd_internacoes) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_internacoes_zika,
    COALESCE(SUM(t.qtd_obitos_hospitalares) FILTER (WHERE t.doenca = 'Dengue'), 0) AS qtd_obitos_hospitalares_dengue,
    COALESCE(SUM(t.qtd_obitos_hospitalares) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS qtd_obitos_hospitalares_chikungunya,
    COALESCE(SUM(t.qtd_obitos_hospitalares) FILTER (WHERE t.doenca = 'Zika'), 0) AS qtd_obitos_hospitalares_zika,
    COALESCE(SUM(t.dias_uti) FILTER (WHERE t.doenca = 'Dengue'), 0) AS dias_uti_dengue,
    COALESCE(SUM(t.dias_uti) FILTER (WHERE t.doenca = 'Chikungunya'), 0) AS dias_uti_chikungunya,
    COALESCE(SUM(t.dias_uti) FILTER (WHERE t.doenca = 'Zika'), 0) AS dias_uti_zika
FROM grade g
LEFT JOIN tudo t
  ON t.ano = g.ano AND t.id_localidade = g.id_localidade
 AND t.id_raca_cor = g.id_raca_cor
GROUP BY g.ano, g.id_localidade, g.cod_ibge, g.municipio, g.uf, g.regiao,
    g.regiao_saude, g.macrorregiao_saude, g.id_raca_cor, g.raca_cor;

-- 6. Fluxo hospitalar mensal residência -> ocorrência, doenças em colunas
CREATE OR REPLACE VIEW vw_tab_fluxo_hospitalar AS
SELECT
    ano, mes,
    id_localidade_residencia, cod_ibge_residencia::TEXT AS cod_ibge_residencia,
    municipio_residencia, uf_residencia, regiao_saude_residencia,
    lat_residencia, lon_residencia,
    id_localidade_ocorrencia, cod_ibge_ocorrencia::TEXT AS cod_ibge_ocorrencia,
    municipio_ocorrencia, uf_ocorrencia, regiao_saude_ocorrencia,
    lat_ocorrencia, lon_ocorrencia,
    fluxo_intermunicipal, fluxo_interestadual, distancia_km,
    COALESCE(SUM(qtd_internacoes) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_internacoes_dengue,
    COALESCE(SUM(qtd_internacoes) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_internacoes_chikungunya,
    COALESCE(SUM(qtd_internacoes) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_internacoes_zika,
    COALESCE(SUM(qtd_obitos_hospitalares) FILTER (WHERE doenca = 'Dengue'), 0) AS qtd_obitos_hospitalares_dengue,
    COALESCE(SUM(qtd_obitos_hospitalares) FILTER (WHERE doenca = 'Chikungunya'), 0) AS qtd_obitos_hospitalares_chikungunya,
    COALESCE(SUM(qtd_obitos_hospitalares) FILTER (WHERE doenca = 'Zika'), 0) AS qtd_obitos_hospitalares_zika,
    COALESCE(SUM(dias_permanencia) FILTER (WHERE doenca = 'Dengue'), 0) AS dias_permanencia_dengue,
    COALESCE(SUM(dias_permanencia) FILTER (WHERE doenca = 'Chikungunya'), 0) AS dias_permanencia_chikungunya,
    COALESCE(SUM(dias_permanencia) FILTER (WHERE doenca = 'Zika'), 0) AS dias_permanencia_zika,
    COALESCE(SUM(dias_uti) FILTER (WHERE doenca = 'Dengue'), 0) AS dias_uti_dengue,
    COALESCE(SUM(dias_uti) FILTER (WHERE doenca = 'Chikungunya'), 0) AS dias_uti_chikungunya,
    COALESCE(SUM(dias_uti) FILTER (WHERE doenca = 'Zika'), 0) AS dias_uti_zika,
    COALESCE(SUM(valor_sus) FILTER (WHERE doenca = 'Dengue'), 0) AS valor_sus_dengue,
    COALESCE(SUM(valor_sus) FILTER (WHERE doenca = 'Chikungunya'), 0) AS valor_sus_chikungunya,
    COALESCE(SUM(valor_sus) FILTER (WHERE doenca = 'Zika'), 0) AS valor_sus_zika
FROM dm_fluxo_hospitalar_mensal
GROUP BY ano, mes, id_localidade_residencia, cod_ibge_residencia,
    municipio_residencia, uf_residencia, regiao_saude_residencia,
    lat_residencia, lon_residencia, id_localidade_ocorrencia,
    cod_ibge_ocorrencia, municipio_ocorrencia, uf_ocorrencia,
    regiao_saude_ocorrencia, lat_ocorrencia, lon_ocorrencia,
    fluxo_intermunicipal, fluxo_interestadual, distancia_km;

-- 7. Capacidade e demanda mensal municipal completa.
--    Estoque semiaditivo; razões são do mês. Foto anual: filtrar mes=12.
CREATE OR REPLACE VIEW vw_tab_capacidade_mensal AS
SELECT
    ano, mes, id_localidade_ocorrencia, cod_ibge::TEXT AS cod_ibge,
    municipio, uf, regiao, regiao_saude, macrorregiao_saude,
    latitude, longitude,
    qtd_leitos_sus, qtd_leitos_uti, qtd_estabelecimentos, qtd_equipes_aps,
    qtd_internacoes_recebidas, qtd_internacoes_residentes,
    qtd_internacoes_nao_residentes, qtd_obitos_hospitalares,
    dias_permanencia, dias_uti, valor_sus, qtd_obitos_sim_ocorrencia,
    taxa_invasao, internacoes_100_leitos, dias_uti_por_leito
FROM dm_capacidade_assistencial;

-- 8. Fluxo de óbitos SIM anual residência -> ocorrência, doenças em colunas
CREATE OR REPLACE VIEW vw_tab_obitos_fluxo_anual AS
SELECT
    t.ano,
    lr.id_localidade AS id_localidade_residencia,
    lr.cod_ibge::TEXT AS cod_ibge_residencia, lr.municipio AS municipio_residencia,
    lr.uf AS uf_residencia, lr.regiao_saude AS regiao_saude_residencia,
    lr.latitude AS lat_residencia, lr.longitude AS lon_residencia,
    lo.id_localidade AS id_localidade_ocorrencia,
    lo.cod_ibge::TEXT AS cod_ibge_ocorrencia, lo.municipio AS municipio_ocorrencia,
    lo.uf AS uf_ocorrencia, lo.regiao_saude AS regiao_saude_ocorrencia,
    lo.latitude AS lat_ocorrencia, lo.longitude AS lon_ocorrencia,
    (lr.id_localidade <> lo.id_localidade) AS fluxo_intermunicipal,
    (lr.uf <> lo.uf) AS fluxo_interestadual,
    COALESCE(SUM(f.qtd_obitos_sim) FILTER (WHERE d.doenca = 'Dengue'), 0) AS qtd_obitos_sim_dengue,
    COALESCE(SUM(f.qtd_obitos_sim) FILTER (WHERE d.doenca = 'Chikungunya'), 0) AS qtd_obitos_sim_chikungunya,
    COALESCE(SUM(f.qtd_obitos_sim) FILTER (WHERE d.doenca = 'Zika'), 0) AS qtd_obitos_sim_zika,
    COALESCE(SUM(f.qtd_obitos_gestacao) FILTER (WHERE d.doenca = 'Dengue'), 0) AS qtd_obitos_gestacao_dengue,
    COALESCE(SUM(f.qtd_obitos_gestacao) FILTER (WHERE d.doenca = 'Chikungunya'), 0) AS qtd_obitos_gestacao_chikungunya,
    COALESCE(SUM(f.qtd_obitos_gestacao) FILTER (WHERE d.doenca = 'Zika'), 0) AS qtd_obitos_gestacao_zika
FROM f_obito_arbovirose f
JOIN d_tempo t ON t.id_tempo = f.id_tempo
JOIN d_doenca d ON d.id_doenca = f.id_doenca
JOIN d_localidade lr ON lr.id_localidade = f.id_localidade_residencia
JOIN d_localidade lo ON lo.id_localidade = f.id_localidade_ocorrencia
GROUP BY t.ano, lr.id_localidade, lr.cod_ibge, lr.municipio, lr.uf,
    lr.regiao_saude, lr.latitude, lr.longitude, lo.id_localidade,
    lo.cod_ibge, lo.municipio, lo.uf, lo.regiao_saude, lo.latitude,
    lo.longitude;
