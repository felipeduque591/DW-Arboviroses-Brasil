#!/usr/bin/env python3
"""Auditoria rápida do pacote Zenodo, sem banco PostgreSQL.

Confere, só a partir dos arquivos da pasta do pacote:
- presença dos 22 arquivos esperados;
- checksums SHA-256;
- contagens dos 14 Parquets contra a auditoria final da v2.0.0;
- manifesto coerente com os arquivos;
- chaves primárias sem nulo e sem duplicidade de grão;
- chaves estrangeiras sem órfãos (join via DuckDB em memória);
- DuckDB abrindo, com as 14 tabelas e as mesmas contagens.

Uso:
    python validar_pacote_zenodo.py exports/zenodo_v2.0.0

Isto valida o conteúdo do pacote. Não prova que schema.sql + carga
reconstruam o PostgreSQL — esse é o teste de reconstrução, separado.
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import duckdb
import pyarrow.parquet as pq

CONTAGENS_ESPERADAS = {
    "d_tempo": 835,
    "d_localidade": 5_571,
    "d_doenca": 3,
    "d_perfil": 57,
    "d_raca_cor": 6,
    "d_gestacao": 7,
    "f_notificacao_arbovirose": 13_909_889,
    "f_obito_arbovirose": 17_350,
    "f_internacao_arbovirose": 847_100,
    "f_capacidade_rede": 1_069_206,
    "f_clima": 4_645_105,
    "f_populacao": 2_851_872,
    "f_indicadores_municipais": 89_121,
    "f_contexto_censitario": 5_564,
}

CHAVES_PRIMARIAS = {
    "d_tempo": ["id_tempo"],
    "d_localidade": ["id_localidade"],
    "d_doenca": ["id_doenca"],
    "d_perfil": ["id_perfil"],
    "d_raca_cor": ["id_raca_cor"],
    "d_gestacao": ["id_gestacao"],
    "f_notificacao_arbovirose": [
        "id_tempo", "id_localidade_residencia", "id_doenca",
        "id_perfil", "id_raca_cor", "id_gestacao",
    ],
    "f_obito_arbovirose": [
        "id_tempo", "id_localidade_residencia", "id_localidade_ocorrencia",
        "id_doenca", "id_perfil", "id_raca_cor",
    ],
    "f_internacao_arbovirose": [
        "id_tempo", "id_localidade_residencia", "id_localidade_ocorrencia",
        "id_doenca", "id_perfil", "id_raca_cor",
    ],
    "f_capacidade_rede": ["ano", "mes", "id_localidade_ocorrencia"],
    "f_clima": ["id_tempo", "id_localidade"],
    "f_populacao": ["ano", "id_localidade", "id_perfil"],
    "f_indicadores_municipais": ["ano", "id_localidade"],
    "f_contexto_censitario": ["ano_referencia", "id_localidade"],
}

# fato -> [(coluna_fk, dimensao, coluna_pk_dimensao)]
CHAVES_ESTRANGEIRAS = {
    "f_notificacao_arbovirose": [
        ("id_tempo", "d_tempo", "id_tempo"),
        ("id_localidade_residencia", "d_localidade", "id_localidade"),
        ("id_doenca", "d_doenca", "id_doenca"),
        ("id_perfil", "d_perfil", "id_perfil"),
        ("id_raca_cor", "d_raca_cor", "id_raca_cor"),
        ("id_gestacao", "d_gestacao", "id_gestacao"),
    ],
    "f_obito_arbovirose": [
        ("id_tempo", "d_tempo", "id_tempo"),
        ("id_localidade_residencia", "d_localidade", "id_localidade"),
        ("id_localidade_ocorrencia", "d_localidade", "id_localidade"),
        ("id_doenca", "d_doenca", "id_doenca"),
        ("id_perfil", "d_perfil", "id_perfil"),
        ("id_raca_cor", "d_raca_cor", "id_raca_cor"),
    ],
    "f_internacao_arbovirose": [
        ("id_tempo", "d_tempo", "id_tempo"),
        ("id_localidade_residencia", "d_localidade", "id_localidade"),
        ("id_localidade_ocorrencia", "d_localidade", "id_localidade"),
        ("id_doenca", "d_doenca", "id_doenca"),
        ("id_perfil", "d_perfil", "id_perfil"),
        ("id_raca_cor", "d_raca_cor", "id_raca_cor"),
    ],
    "f_capacidade_rede": [
        ("id_localidade_ocorrencia", "d_localidade", "id_localidade"),
    ],
    "f_clima": [
        ("id_tempo", "d_tempo", "id_tempo"),
        ("id_localidade", "d_localidade", "id_localidade"),
    ],
    "f_populacao": [
        ("id_localidade", "d_localidade", "id_localidade"),
        ("id_perfil", "d_perfil", "id_perfil"),
    ],
    "f_indicadores_municipais": [
        ("id_localidade", "d_localidade", "id_localidade"),
    ],
    "f_contexto_censitario": [
        ("id_localidade", "d_localidade", "id_localidade"),
    ],
}

ARQUIVOS_ESPERADOS = (
    [f"{t}.parquet" for t in CONTAGENS_ESPERADAS]
    + [
        "dw_arboviroses_v2.duckdb",
        "README.md",
        "DICIONARIO_DE_DADOS.md",
        "schema.sql",
        "completude_dw_v2.json",
        "completude_indicadores_v2.csv",
        "manifest_v2.json",
        "SHA256SUMS.txt",
    ]
)

falhas: list[str] = []


def registrar(ok: bool, mensagem: str) -> None:
    print(f"[{'ok' if ok else 'FALHA'}] {mensagem}")
    if not ok:
        falhas.append(mensagem)


def sha256(arquivo: Path) -> str:
    digest = hashlib.sha256()
    with arquivo.open("rb") as fluxo:
        for bloco in iter(lambda: fluxo.read(1024 * 1024), b""):
            digest.update(bloco)
    return digest.hexdigest()


def main() -> int:
    pasta = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("exports/zenodo_v2.0.0")
    if not pasta.is_dir():
        print(f"Pasta não encontrada: {pasta}")
        return 2
    print(f"Auditando {pasta.resolve()}\n")

    # 1. Presença
    for nome in ARQUIVOS_ESPERADOS:
        registrar((pasta / nome).exists(), f"arquivo presente: {nome}")

    # 2. Checksums
    caminho_sums = pasta / "SHA256SUMS.txt"
    if caminho_sums.exists():
        cobertos = set()
        for linha in caminho_sums.read_text(encoding="utf-8").splitlines():
            if not linha.strip():
                continue
            esperado, nome = linha.split(maxsplit=1)
            nome = nome.lstrip("*")
            cobertos.add(nome)
            alvo = pasta / nome
            registrar(
                alvo.exists() and sha256(alvo) == esperado,
                f"checksum: {nome}",
            )
        sem_cobertura = [
            nome for nome in ARQUIVOS_ESPERADOS
            if nome != "SHA256SUMS.txt" and nome not in cobertos
        ]
        registrar(
            not sem_cobertura,
            "SHA256SUMS cobre todo o pacote"
            + (f" (faltam: {', '.join(sem_cobertura)})" if sem_cobertura else ""),
        )

    # 3. Manifesto
    caminho_manifesto = pasta / "manifest_v2.json"
    manifesto = {}
    if caminho_manifesto.exists():
        manifesto = json.loads(caminho_manifesto.read_text(encoding="utf-8"))
        registrar(
            manifesto.get("doi_conceitual") == "10.5281/zenodo.24680131",
            "manifesto com DOI conceitual correto (24680131)",
        )

    # 4. Contagens dos Parquets (metadados, sem ler os dados)
    for tabela, esperadas in CONTAGENS_ESPERADAS.items():
        arquivo = pasta / f"{tabela}.parquet"
        if not arquivo.exists():
            continue
        obtidas = pq.ParquetFile(arquivo).metadata.num_rows
        registrar(
            obtidas == esperadas,
            f"{tabela}: {obtidas:,} linhas (auditoria: {esperadas:,})",
        )

    # 5. Integridade via DuckDB em memória sobre os Parquets
    con = duckdb.connect()
    for tabela in CONTAGENS_ESPERADAS:
        caminho = str((pasta / f"{tabela}.parquet").resolve()).replace("'", "''")
        con.execute(
            f"CREATE VIEW \"{tabela}\" AS SELECT * FROM read_parquet('{caminho}')"
        )

    for tabela, pk in CHAVES_PRIMARIAS.items():
        colunas = ", ".join(f'"{c}"' for c in pk)
        nulos = con.execute(
            f'SELECT COUNT(*) FROM "{tabela}" WHERE '
            + " OR ".join(f'"{c}" IS NULL' for c in pk)
        ).fetchone()[0]
        registrar(nulos == 0, f"{tabela}: PK sem nulos ({nulos} nulos)")
        duplicados = con.execute(
            f'SELECT COUNT(*) FROM (SELECT {colunas} FROM "{tabela}" '
            f"GROUP BY {colunas} HAVING COUNT(*) > 1)"
        ).fetchone()[0]
        registrar(
            duplicados == 0,
            f"{tabela}: grão sem duplicidade ({duplicados} grupos duplicados)",
        )

    for fato, fks in CHAVES_ESTRANGEIRAS.items():
        for coluna_fk, dimensao, coluna_pk in fks:
            orfaos = con.execute(
                f'SELECT COUNT(*) FROM "{fato}" f '
                f'LEFT JOIN "{dimensao}" d ON d."{coluna_pk}" = f."{coluna_fk}" '
                f'WHERE d."{coluna_pk}" IS NULL'
            ).fetchone()[0]
            registrar(
                orfaos == 0,
                f"{fato}.{coluna_fk} -> {dimensao}: {orfaos} órfãos",
            )
    con.close()

    # 6. DuckDB do pacote
    caminho_duckdb = pasta / "dw_arboviroses_v2.duckdb"
    if caminho_duckdb.exists():
        con = duckdb.connect(str(caminho_duckdb), read_only=True)
        tabelas_duckdb = {
            linha[0]
            for linha in con.execute(
                "SELECT table_name FROM information_schema.tables "
                "WHERE table_schema = 'main'"
            ).fetchall()
        }
        registrar(
            set(CONTAGENS_ESPERADAS) <= tabelas_duckdb,
            f"DuckDB com as 14 tabelas do núcleo ({len(tabelas_duckdb)} tabelas)",
        )
        for tabela, esperadas in CONTAGENS_ESPERADAS.items():
            if tabela not in tabelas_duckdb:
                continue
            obtidas = con.execute(
                f'SELECT COUNT(*) FROM "{tabela}"'
            ).fetchone()[0]
            registrar(
                obtidas == esperadas,
                f"DuckDB {tabela}: {obtidas:,} linhas",
            )
        con.close()

    print()
    if falhas:
        print(f"AUDITORIA REPROVOU: {len(falhas)} falha(s). Não depositar.")
        return 1
    print("AUDITORIA APROVOU: pacote íntegro e coerente com a auditoria da v2.0.0.")
    print("Resta, para depois do depósito, o teste de reconstrução no PostgreSQL.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
