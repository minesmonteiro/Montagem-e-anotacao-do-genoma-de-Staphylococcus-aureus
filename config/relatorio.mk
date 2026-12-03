# Relatorio: usa apenas Python/ReportLab ja instalados no container.
# A alteracao de nomes/emails volta a gerar apenas o PDF.
deliverables/relatorio.pdf: \
    scripts/gerar_relatorio.py \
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
	/opt/report/bin/python scripts/gerar_relatorio.py

.PHONY: relatorio
relatorio: deliverables/relatorio.pdf
all: relatorio
