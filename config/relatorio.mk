deliverables/relatorio.pdf: \
    scripts/relatorio.ipynb \
    config/relatorio.json \
    config/illumina_fastp.mk \
    workflow.def \
    resultados.tsv \
    results/evaluation/comparacao_completa.tsv \
    results/qc/illumina/fastp.json \
    results/evaluation/illumina/quast_reference/report.tsv \
    results/evaluation/nanopore/quast_reference/report.tsv \
    results/evaluation/hybrid/quast_reference/report.tsv \
    results/evaluation/nanopore_pilon/quast_reference/report.tsv
	/opt/report/bin/python -c 'import json; from pathlib import Path; p = Path("scripts/relatorio.ipynb"); nb = json.loads(p.read_text(encoding="utf-8")); contexto = {"__name__": "__main__"}; [exec(compile("".join(c["source"]), str(p), "exec"), contexto) for c in nb["cells"] if c["cell_type"] == "code"]'

.PHONY: relatorio
relatorio: deliverables/relatorio.pdf
all: relatorio
