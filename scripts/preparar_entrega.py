import gzip
from collections import Counter
from pathlib import Path


def sequencias(fasta):
    resultado = []
    atual = []
    for linha in fasta.splitlines():
        if linha.startswith(">"):
            if atual:
                resultado.append("".join(atual).upper())
            atual = []
        elif linha.strip():
            atual.append(linha.strip())
    if atual:
        resultado.append("".join(atual).upper())
    return Counter(resultado)


montagem = Path(
    "results/assembly/nanopore_pilon/polished.fasta"
).read_text()

gff = Path(
    "results/annotation/nanopore_pilon/nanopore_pilon.gff"
).read_text()

if "##FASTA\n" not in gff:
    raise ValueError("A anotação GFF não contém as sequências FASTA.")

fasta = gff.split("##FASTA\n", 1)[1]

if not sequencias(fasta) or sequencias(fasta) != sequencias(montagem):
    raise ValueError("As sequências da anotação diferem da montagem polida.")

destino = Path("deliverables")
destino.mkdir(exist_ok=True)

for nome, texto in [
    ("genome.fasta.gz", fasta),
    ("genome.gff.gz", gff),
]:
    caminho = destino / nome
    temporario = caminho.with_suffix(".tmp")
    with temporario.open("wb") as ficheiro:
        with gzip.GzipFile(
            filename="", mode="wb", fileobj=ficheiro, mtime=0
        ) as comprimido:
            comprimido.write(texto.encode("utf-8"))
    temporario.replace(caminho)
    print(f"Criado: {caminho}")

print("Verificado: genoma e anotação contêm as mesmas sequências.")
