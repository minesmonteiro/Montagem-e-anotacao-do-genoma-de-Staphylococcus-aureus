# SEQ — Sequenciação de Genomas e Metagenómica

Montagem e anotação do genoma de *Staphylococcus aureus* (2026/2027).

## Elementos do grupo

- Maria Inês Monteiro — up202403759@up.pt
- Vera Kuzmik — up202405360@up.pt

## Execução

Na raiz do repositório, num sistema Linux com Apptainer:

```bash
apptainer build workflow.sif workflow.def
apptainer run workflow.sif
```

O container invoca `./go.sh`, que executa o Makefile. Os dados são descarregados automaticamente. Para gerar apenas o relatório e as suas dependências: `apptainer run workflow.sif relatorio`.

## Estrutura

- `config/`: parâmetros de filtragem.
- `scripts/`: extração de métricas e preparação da entrega.
- `report/relatorio.ipynb`: código-fonte do relatório e identificação dos autores.
- `data/`: reads, referência e base BUSCO (gerados/descarregados).
- `results/`: QC, montagem, polimento, avaliação e anotação.
- `deliverables/`: genoma e anotação comprimidos, tabela e PDF.
- `resultados.tsv`: tabela comparativa obrigatória.

## Software

Versões definidas em `workflow.def`: FastQC 0.11.9+dfsg-5, fastp 0.20.1+dfsg-1, fastq_utils 0.25.3, MultiQC 1.35, SPAdes 3.15.5, QUAST 5.2.0, BUSCO 5.8.2, Prokka 1.15.6, minimap2 2.28, samtools 1.21, BLAST 2.16.0, NanoPlot 1.48.0, Filtlong 0.2.1, Flye 2.9.6, ReportLab 4.2.5, BWA-MEM2 2.2.1, Pilon 1.24 e OpenJDK 11.

## Dados

Illumina: SRR13745244; Nanopore: SRR13745250; referência: GCA_018093205.1.
