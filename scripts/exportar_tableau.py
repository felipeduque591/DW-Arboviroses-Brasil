"""Exporta as views do Tableau Public para CSV.

Uso (cmd, a partir da raiz do repositório):
    python scripts\\exportar_tableau.py

Opções:
    --refresh-marts   roda CALL refresh_all_marts() antes de exportar
    --saida PASTA     pasta de saída (padrão: exports\\tableau_v2)
    --somente VIEW    exporta só uma view (pode repetir a opção)

Pré-requisitos: DATABASE_URL no .env da raiz e sql/tableau_views.sql
presente. As views são (re)criadas a cada execução, então o CSV sempre
reflete o SQL versionado. Os CSVs usam vírgula e ponto decimal, que é o
que o Tableau espera; código IBGE já vem como texto das views.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import create_engine, text

_PASTA_SCRIPT = Path(__file__).resolve().parent
RAIZ = next(
    (
        candidata
        for candidata in (_PASTA_SCRIPT, _PASTA_SCRIPT.parent, Path.cwd())
        if (candidata / "README.md").exists()
        and (candidata / "sql" / "schema.sql").exists()
    ),
    Path.cwd(),
)
load_dotenv(RAIZ / ".env")

VIEWS = [
    "vw_tab_panorama_anual",
    "vw_tab_semanal_municipio",
    "vw_tab_perfil_municipal",
    "vw_tab_perfil_uf",
    "vw_tab_equidade_municipal",
    "vw_tab_fluxo_hospitalar",
    "vw_tab_capacidade_mensal",
    "vw_tab_obitos_fluxo_anual",
]

LIMITE_LINHAS_WORKBOOK = 15_000_000


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh-marts", action="store_true",
                        help="atualiza as data marts antes de exportar")
    parser.add_argument("--saida", default="exports/tableau_v2",
                        help="pasta de saída (padrão: exports/tableau_v2)")
    parser.add_argument("--somente", action="append", choices=VIEWS,
                        help="exporta só esta view (repetível)")
    args = parser.parse_args()

    database_url = os.getenv("DATABASE_URL")
    if not database_url:
        print("[ERRO] DATABASE_URL não encontrada no .env da raiz.")
        return 1

    sql_views = RAIZ / "sql" / "tableau_views.sql"
    if not sql_views.exists():
        print(f"[ERRO] {sql_views} não existe. Copie o tableau_views.sql "
              "para sql/ antes de rodar.")
        return 1

    saida = RAIZ / args.saida
    saida.mkdir(parents=True, exist_ok=True)
    views = args.somente or VIEWS

    engine = create_engine(database_url)
    manifesto = {
        "gerado_em": datetime.now(timezone.utc).isoformat(),
        "limite_linhas_workbook": LIMITE_LINHAS_WORKBOOK,
        "arquivos": [],
    }
    total_linhas = 0

    with engine.connect() as conn:
        if args.refresh_marts:
            print("[..] refresh_all_marts()...")
            conn.execute(text("CALL refresh_all_marts()"))
            conn.commit()

        print("[..] criando/atualizando views de sql/tableau_views.sql...")
        conn.execute(text(sql_views.read_text(encoding="utf-8")))
        conn.commit()

        bruto = conn.connection.dbapi_connection
        for view in views:
            destino = saida / f"{view}.csv"
            print(f"[..] exportando {view}...")
            with bruto.cursor() as cur, destino.open("wb") as arquivo:
                cur.copy_expert(
                    f"COPY (SELECT * FROM {view}) TO STDOUT "
                    "WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')",
                    arquivo,
                )
            linhas = conn.execute(
                text(f"SELECT count(*) FROM {view}")
            ).scalar_one()
            tamanho_mb = destino.stat().st_size / 1_048_576
            total_linhas += linhas
            manifesto["arquivos"].append(
                {"view": view, "arquivo": destino.name,
                 "linhas": linhas, "tamanho_mb": round(tamanho_mb, 1)}
            )
            print(f"[ok] {destino.name}: {linhas:,} linhas, "
                  f"{tamanho_mb:,.1f} MB".replace(",", "."))

    manifesto["total_linhas"] = total_linhas
    manifesto["pct_limite"] = round(
        100 * total_linhas / LIMITE_LINHAS_WORKBOOK, 1)
    (saida / "manifesto_tableau.json").write_text(
        json.dumps(manifesto, indent=2, ensure_ascii=False),
        encoding="utf-8",
    )

    print(f"\nTotal: {total_linhas:,} linhas "
          f"({manifesto['pct_limite']}% do limite de 15 milhões)"
          .replace(",", "."))
    if total_linhas > LIMITE_LINHAS_WORKBOOK:
        print("[AVISO] Total acima do limite do Tableau Public. "
              "Não importe tudo no mesmo workbook.")
        return 2
    print(f"CSVs em {saida}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
