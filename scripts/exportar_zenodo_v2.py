from __future__ import annotations

import hashlib
import json
import os
from datetime import datetime, timezone
from pathlib import Path

import duckdb
import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, inspect, text

# Raiz do repositório: aceita o script na raiz ou em scripts/, e funciona
# de qualquer diretório de execução. A raiz é a primeira pasta candidata
# que contém README.md e sql/schema.sql.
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

VERSAO = "v2.0.0"
SAIDA_DIR = RAIZ / os.getenv("ZENODO_EXPORT_DIR", f"exports/zenodo_{VERSAO}")
COMPRESSION = os.getenv("PARQUET_COMPRESSION", "zstd")
GERAR_DUCKDB = os.getenv("GERAR_DUCKDB", "true").lower() in {"1", "true", "sim", "yes"}
DUCKDB_FILENAME = os.getenv("DUCKDB_FILENAME", "dw_arboviroses_v2.duckdb")

# Nomes exatos conforme schema.sql (6 dimensões + 8 fatos; sem views/marts)
TABELAS_ZENODO = [
    # Dimensões
    "d_tempo",
    "d_localidade",
    "d_doenca",
    "d_perfil",
    "d_raca_cor",
    "d_gestacao",
    # Fatos
    "f_notificacao_arbovirose",
    "f_obito_arbovirose",
    "f_internacao_arbovirose",
    "f_capacidade_rede",
    "f_clima",
    "f_populacao",
    "f_indicadores_municipais",
    "f_contexto_censitario",
]


CONTAGENS_ESPERADAS = {
    "d_tempo": 835,
    "d_localidade": 5571,
    "d_doenca": 3,
    "d_perfil": 57,
    "d_raca_cor": 6,
    "d_gestacao": 7,
    "f_notificacao_arbovirose": 13909889,
    "f_obito_arbovirose": 17350,
    "f_internacao_arbovirose": 847100,
    "f_capacidade_rede": 1069206,
    "f_clima": 4645105,
    "f_populacao": 2851872,
    "f_indicadores_municipais": 89121,
    "f_contexto_censitario": 5564,
}


def get_engine():
    db_url = os.getenv("DATABASE_URL")
    if db_url:
        return create_engine(db_url)

    host = os.getenv("DB_HOST", "localhost")
    port = os.getenv("DB_PORT", "5432")
    name = os.getenv("DB_NAME", "dw_arboviroses")
    user = os.getenv("DB_USER", "postgres")
    password = os.getenv("DB_PASSWORD", "")
    return create_engine(f"postgresql+psycopg2://{user}:{password}@{host}:{port}/{name}")


def sha256_arquivo(caminho: Path) -> str:
    h = hashlib.sha256()
    with caminho.open("rb") as f:
        for bloco in iter(lambda: f.read(1024 * 1024), b""):
            h.update(bloco)
    return h.hexdigest()


def montar_duckdb_dos_parquets(parquet_arquivos: list[tuple[str, Path]]) -> Path | None:
    if not GERAR_DUCKDB or not parquet_arquivos:
        return None

    db_path = SAIDA_DIR / DUCKDB_FILENAME
    if db_path.exists():
        db_path.unlink()

    con = duckdb.connect(str(db_path))
    try:
        con.execute("CREATE SCHEMA IF NOT EXISTS main;")
        for tabela, pq_path in parquet_arquivos:
            pq_posix = pq_path.resolve().as_posix()
            con.execute(
                f'CREATE OR REPLACE TABLE main."{tabela}" AS '
                f"SELECT * FROM read_parquet('{pq_posix}');"
            )
            print(f"[DUCKDB] Tabela main.{tabela} carregada de {pq_path.name}")
    finally:
        con.close()

    return db_path


def exportar_tabelas_zenodo() -> None:
    SAIDA_DIR.mkdir(parents=True, exist_ok=True)
    engine = get_engine()
    insp = inspect(engine)

    tabelas_banco = set(insp.get_table_names(schema="public"))

    manifesto = {
        "dataset": "DW-ArbovirosesBR",
        "versao": VERSAO,
        "escopo": "tabelas_apenas_mais_duckdb",
        "licenca": "CC-BY-4.0",
        "doi_conceitual": "10.5281/zenodo.24680131",
        "gerado_em_utc": datetime.now(timezone.utc).isoformat(),
        "compressao_parquet": COMPRESSION,
        "arquivos": [],
        "tabelas_ausentes": [],
    }

    arquivos_para_hash: list[tuple[str, Path, dict]] = []
    parquets_gerados: list[tuple[str, Path]] = []

    with engine.connect() as conn:
        for tabela in TABELAS_ZENODO:
            if tabela not in tabelas_banco:
                raise SystemExit(
                    f"Tabela public.{tabela} não encontrada; pacote abortado."
                )

            df = pd.read_sql(text(f"SELECT * FROM public.{tabela}"), conn)
            esperadas = CONTAGENS_ESPERADAS[tabela]
            if len(df) != esperadas:
                raise SystemExit(
                    f"{tabela}: banco tem {len(df):,} linhas, "
                    f"auditoria da v2.0.0 tem {esperadas:,}; pacote abortado."
                )
            destino = SAIDA_DIR / f"{tabela}.parquet"

            df.to_parquet(
                destino,
                engine="pyarrow",
                compression=COMPRESSION,
                index=False,
            )

            parquets_gerados.append((tabela, destino))
            arquivos_para_hash.append(
                (
                    destino.name,
                    destino,
                    {
                        "tipo": "parquet",
                        "tabela": f"public.{tabela}",
                        "linhas": int(len(df)),
                        "colunas": int(len(df.columns)),
                    },
                )
            )
            print(f"[OK] {destino.name} — {len(df):,} linhas x {len(df.columns)} colunas")

    db_path = montar_duckdb_dos_parquets(parquets_gerados)
    if db_path is not None:
        arquivos_para_hash.append(
            (
                db_path.name,
                db_path,
                {
                    "tipo": "duckdb",
                    "origem": "parquets_exportados",
                    "tabelas": [t for t, _ in parquets_gerados],
                },
            )
        )

    documentos = [
        (RAIZ / "README.md", "README.md"),
        (RAIZ / "DICIONARIO_DE_DADOS.md", "DICIONARIO_DE_DADOS.md"),
        (RAIZ / "sql/schema.sql", "schema.sql"),
    ]
    for origem, nome in documentos:
        if not origem.exists():
            raise SystemExit(f"Documento obrigatório ausente: {origem}")
        destino = SAIDA_DIR / nome
        conteudo = origem.read_bytes()
        if nome in {"README.md", "DICIONARIO_DE_DADOS.md"}:
            # TRANSFORMACOES_ETL.md fica só no GitHub; o link relativo
            # apontaria para um arquivo ausente no pacote do Zenodo.
            conteudo = conteudo.replace(
                b"](TRANSFORMACOES_ETL.md)",
                b"](https://github.com/felipeduque591/Data-Warehouse-Dengue-Brasil/blob/main/TRANSFORMACOES_ETL.md)",
            )
        destino.write_bytes(conteudo)
        print(f"[DOC] {nome} copiado para o pacote")
        arquivos_para_hash.append(
            (nome, destino, {"tipo": "documentacao", "origem": str(origem).replace("\\", "/")})
        )

    for rel in ("completude_dw_v2.json", "completude_indicadores_v2.csv"):
        origem = RAIZ / "dados/auditoria" / rel
        if origem.exists():
            destino = SAIDA_DIR / rel
            destino.write_bytes(origem.read_bytes())
            arquivos_para_hash.append(
                (
                    destino.name,
                    destino,
                    {
                        "tipo": "auditoria",
                        "origem": str(origem).replace("\\", "/"),
                    },
                )
            )

    sha_lines: list[str] = []
    for nome, caminho, meta in arquivos_para_hash:
        digest = sha256_arquivo(caminho)
        tamanho = caminho.stat().st_size
        sha_lines.append(f"{digest}  {nome}")
        manifesto["arquivos"].append(
            {
                "arquivo": nome,
                "bytes": tamanho,
                "sha256": digest,
                **meta,
            }
        )

    # Manifesto primeiro, SHA256SUMS por último cobrindo também o manifesto.
    # (O manifesto não guarda o hash do SHA256SUMS: seria referência circular.)
    manifesto["checksums_arquivo"] = {"arquivo": "SHA256SUMS.txt"}
    manifesto_path = SAIDA_DIR / "manifest_v2.json"
    manifesto_path.write_text(
        json.dumps(manifesto, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    sha_lines.append(f"{sha256_arquivo(manifesto_path)}  {manifesto_path.name}")

    sha_path = SAIDA_DIR / "SHA256SUMS.txt"
    sha_path.write_text("\n".join(sorted(sha_lines, key=lambda l: l.split(maxsplit=1)[1])) + "\n", encoding="utf-8")
    print(f"\nExportação e checksums concluídos em: {SAIDA_DIR.resolve()}")


if __name__ == "__main__":
    exportar_tabelas_zenodo()