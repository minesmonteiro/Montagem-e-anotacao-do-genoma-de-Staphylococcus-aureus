import csv
import re
from collections import Counter
from pathlib import Path

base = Path("results/evaluation/nanopore_pilon")

with (base / "quast_reference/report.tsv").open() as handle:
    quast = {
        row[0]: row[1]
        for row in csv.reader(handle, delimiter="\t")
        if len(row) >= 2
    }

busco_text = (
    base / "busco/short_summary.specific.bacillales_odb10.busco.txt"
).read_text()

complete = re.search(r"C:([\d.]+)%", busco_text)
if complete is None:
    raise ValueError("Não foi encontrada a completude no resumo BUSCO.")

features = Counter()
with Path("results/annotation/nanopore_pilon/nanopore_pilon.gff").open() as handle:
    for line in handle:
        if line.startswith("##FASTA"):
            break
        if line.startswith("#") or not line.strip():
            continue
        fields = line.rstrip("\n").split("\t")
        if len(fields) == 9:
            features[fields[2]] += 1

rows = [
    ("Tamanho_Genoma_bp", quast["Total length"]),
    ("Num_Contigs", quast["# contigs"]),
    ("N50_bp", quast["N50"]),
    ("Maior_Contig_bp", quast["Largest contig"]),
    ("GC_percent", quast["GC (%)"]),
    ("BUSCO_Complete_percent", complete.group(1)),
    ("Num_CDSs", features["CDS"]),
    ("Num_tRNAs", features["tRNA"]),
    ("Num_rRNAs", features["rRNA"]),
]

output = base / "resumo.tsv"
temporary = output.with_suffix(".tsv.tmp")
with temporary.open("w", newline="") as handle:
    writer = csv.writer(handle, delimiter="\t")
    writer.writerow(["Parametro", "Nanopore-polished"])
    writer.writerows(rows)
temporary.replace(output)

print(output.read_text())
