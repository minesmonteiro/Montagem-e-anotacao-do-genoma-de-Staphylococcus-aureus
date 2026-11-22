import csv
import re
from collections import Counter
from pathlib import Path

PARAMETROS = [
    "Tamanho_Genoma_bp",
    "Num_Contigs",
    "N50_bp",
    "GC_percent",
    "BUSCO_Complete_percent",
    "Num_CDSs",
]

FONTES = [
    ("Illumina-only", "illumina", "quast_reference"),
    ("Nanopore-only", "nanopore", "quast_reference"),
    ("Hybrid", "hybrid", "quast_reference"),
    ("GCA_018093205.1", "reference", "quast"),
    ("Nanopore-polished", "nanopore_pilon", "quast_reference"),
]


def ler_resultados(nome, pasta, quast_pasta):
    base = Path("results/evaluation") / pasta

    with (base / quast_pasta / "report.tsv").open() as handle:
        quast = {
            row[0]: row[1]
            for row in csv.reader(handle, delimiter="\t")
            if len(row) >= 2
        }

    busco = (
        base / "busco/short_summary.specific.bacillales_odb10.busco.txt"
    ).read_text()

    complete = re.search(r"C:([\d.]+)%", busco)
    if complete is None:
        raise ValueError(f"Completude BUSCO não encontrada: {nome}")

    features = Counter()
    gff = Path("results/annotation") / pasta / f"{pasta}.gff"
    with gff.open() as handle:
        for line in handle:
            if line.startswith("##FASTA"):
                break
            if line.startswith("#") or not line.strip():
                continue
            fields = line.rstrip("\n").split("\t")
            if len(fields) == 9:
                features[fields[2]] += 1

    return {
        "Tamanho_Genoma_bp": quast["Total length"],
        "Num_Contigs": quast["# contigs"],
        "N50_bp": quast["N50"],
        "GC_percent": quast["GC (%)"],
        "BUSCO_Complete_percent": complete.group(1),
        "Num_CDSs": features["CDS"],
    }


def escrever_tabela(caminho, nomes, resultados):
    caminho.parent.mkdir(parents=True, exist_ok=True)
    temporario = caminho.with_suffix(".tsv.tmp")

    with temporario.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, delimiter="\t")
        writer.writerow(["Parâmetro", *nomes])
        for parametro in PARAMETROS:
            writer.writerow([
                parametro,
                *(resultados[nome][parametro] for nome in nomes),
            ])

    temporario.replace(caminho)
    print(f"\n{caminho}\n{caminho.read_text(encoding='utf-8')}")


def main():
    resultados = {
        nome: ler_resultados(nome, pasta, quast_pasta)
        for nome, pasta, quast_pasta in FONTES
    }
    nomes = [fonte[0] for fonte in FONTES]

    escrever_tabela(Path("resultados.tsv"), nomes[:4], resultados)
    escrever_tabela(
        Path("results/evaluation/comparacao_completa.tsv"),
        nomes,
        resultados,
    )


if __name__ == "__main__":
    main()
