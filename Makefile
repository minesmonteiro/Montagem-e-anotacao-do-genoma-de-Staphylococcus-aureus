.DELETE_ON_ERROR:
.DEFAULT_GOAL := all

include config/illumina_fastp.mk

.PHONY: all qc avaliar-illumina comparar-illumina \
        qc-nanopore filtrar-nanopore montar-nanopore

all: results/qc/illumina/multiqc_report.html \
     avaliar-illumina \
     results/evaluation/illumina/quast_reference/report.tsv \
     results/evaluation/illumina/quast_reference/report.html \
     results/qc/nanopore/raw/NanoStats.txt \
     results/qc/nanopore/raw/NanoPlot-report.html \
     results/qc/nanopore/filtered/NanoStats.txt \
     results/qc/nanopore/filtered/NanoPlot-report.html \
     results/assembly/nanopore/assembly.fasta

qc: results/qc/illumina/multiqc_report.html

avaliar-illumina: results/evaluation/illumina/quast_reference/report.tsv \
    results/evaluation/illumina/quast_reference/report.html \
    results/evaluation/illumina/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/illumina/illumina.gff

comparar-illumina: results/evaluation/illumina/quast_reference/report.tsv \
                  results/evaluation/illumina/quast_reference/report.html

qc-nanopore: results/qc/nanopore/raw/NanoStats.txt \
             results/qc/nanopore/raw/NanoPlot-report.html

filtrar-nanopore: results/qc/nanopore/filtered/NanoStats.txt \
                  results/qc/nanopore/filtered/NanoPlot-report.html

montar-nanopore: results/assembly/nanopore/assembly.fasta


# Download dos reads Illumina

data/SRR13745244_1.fastq.gz:
	mkdir -p data
	curl -fL --retry 3 -o "$@.tmp" \
	    'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/044/SRR13745244/SRR13745244_1.fastq.gz'
	mv "$@.tmp" "$@"

data/SRR13745244_2.fastq.gz:
	mkdir -p data
	curl -fL --retry 3 -o "$@.tmp" \
	    'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/044/SRR13745244/SRR13745244_2.fastq.gz'
	mv "$@.tmp" "$@"


# Validacao dos reads Illumina

results/qc/illumina/raw_validation.ok: \
    data/SRR13745244_1.fastq.gz \
    data/SRR13745244_2.fastq.gz
	mkdir -p results/qc/illumina
	gzip -t $^
	/opt/fastq-utils/bin/fastq_info $^
	touch "$@"


# FastQC dos reads Illumina brutos e limpos

results/qc/illumina/%_fastqc.html \
results/qc/illumina/%_fastqc.zip &: data/%.fastq.gz
	mkdir -p results/qc/illumina
	fastqc -o results/qc/illumina "$<"

results/qc/illumina/SRR13745244_1_fastqc.html \
results/qc/illumina/SRR13745244_1_fastqc.zip \
results/qc/illumina/SRR13745244_2_fastqc.html \
results/qc/illumina/SRR13745244_2_fastqc.zip: | \
    results/qc/illumina/raw_validation.ok


# Filtragem dos reads Illumina

data/SRR13745244_1_clean.fastq.gz \
data/SRR13745244_2_clean.fastq.gz \
results/qc/illumina/fastp.html \
results/qc/illumina/fastp.json &: \
    data/SRR13745244_1.fastq.gz \
    data/SRR13745244_2.fastq.gz \
    config/illumina_fastp.mk | \
    results/qc/illumina/SRR13745244_1_fastqc.html \
    results/qc/illumina/SRR13745244_2_fastqc.html
	mkdir -p results/qc/illumina
	fastp --in1 data/SRR13745244_1.fastq.gz \
	    --in2 data/SRR13745244_2.fastq.gz \
	    --out1 data/SRR13745244_1_clean.fastq.gz \
	    --out2 data/SRR13745244_2_clean.fastq.gz \
	    --detect_adapter_for_pe --cut_tail \
	    --qualified_quality_phred $(ILLUMINA_MIN_QUAL) \
	    --length_required $(ILLUMINA_MIN_LENGTH) \
	    --cut_tail_mean_quality $(ILLUMINA_TAIL_QUAL) \
	    --cut_tail_window_size $(ILLUMINA_TAIL_WINDOW) \
	    --html results/qc/illumina/fastp.html \
	    --json results/qc/illumina/fastp.json


# Relatorio MultiQC Illumina

results/qc/illumina/multiqc_report.html: \
    workflow.def \
    results/qc/illumina/SRR13745244_1_fastqc.zip \
    results/qc/illumina/SRR13745244_2_fastqc.zip \
    results/qc/illumina/SRR13745244_1_clean_fastqc.zip \
    results/qc/illumina/SRR13745244_2_clean_fastqc.zip
	/opt/multiqc/bin/multiqc -f -m fastqc \
	    -o results/qc/illumina results/qc/illumina


# Montagem Illumina com SPAdes

results/assembly/illumina/contigs.fasta: \
    data/SRR13745244_1_clean.fastq.gz \
    data/SRR13745244_2_clean.fastq.gz | \
    results/qc/illumina/multiqc_report.html
	micromamba run -p /opt/spades spades.py --isolate \
	    -1 data/SRR13745244_1_clean.fastq.gz \
	    -2 data/SRR13745244_2_clean.fastq.gz \
	    -t 2 -m 4 \
	    -o results/assembly/illumina


# Base de dados BUSCO

data/busco/bacillales_odb10/dataset.cfg:
	mkdir -p data/busco
	curl -fL --retry 3 \
	    -o data/busco/bacillales_odb10.tar.gz.tmp \
	    'https://busco-data.ezlab.org/v5/data/lineages/bacillales_odb10.2024-01-08.tar.gz'
	tar -xzf data/busco/bacillales_odb10.tar.gz.tmp -C data/busco
	rm data/busco/bacillales_odb10.tar.gz.tmp


# BUSCO Illumina

results/evaluation/illumina/busco/short_summary.specific.bacillales_odb10.busco.txt: \
    results/assembly/illumina/contigs.fasta \
    data/busco/bacillales_odb10/dataset.cfg
	mkdir -p results/evaluation/illumina
	PATH="/opt/busco/bin:$$PATH" /opt/busco/bin/busco \
	    --in results/assembly/illumina/contigs.fasta \
	    --out busco \
	    --out_path results/evaluation/illumina \
	    --mode genome \
	    --lineage_dataset data/busco/bacillales_odb10 \
	    --cpu 2 \
	    --offline \
	    --force


# Anotacao Illumina com Prokka

results/annotation/illumina/illumina.gff \
results/annotation/illumina/illumina.faa \
results/annotation/illumina/illumina.txt &: \
    results/assembly/illumina/contigs.fasta
	mkdir -p results/annotation
	PATH="/opt/prokka/bin:$$PATH" /opt/prokka/bin/prokka \
	    --outdir results/annotation/illumina \
	    --prefix illumina \
	    --locustag ILLUMINA \
	    --kingdom Bacteria \
	    --genus Staphylococcus \
	    --species aureus \
	    --cpus 2 \
	    --force \
	    "$<"


# Download da referencia

data/reference/GCA_018093205.1.zip:
	mkdir -p data/reference
	curl -fL --retry 3 -o "$@.tmp" \
	    'https://api.ncbi.nlm.nih.gov/datasets/v2/genome/accession/GCA_018093205.1/download?include_annotation_type=GENOME_FASTA'
	mv "$@.tmp" "$@"

data/reference/GCA_018093205.1.fasta: \
    data/reference/GCA_018093205.1.zip
	/opt/report/bin/python -c \
	    'import sys, zipfile; from pathlib import Path; z=zipfile.ZipFile(sys.argv[1]); names=[n for n in z.namelist() if n.startswith("ncbi_dataset/data/GCA_018093205.1/") and n.endswith("_genomic.fna")]; assert len(names)==1, f"Esperado um FASTA da referencia; encontrados: {names}"; data=z.read(names[0]); assert data.startswith(b">"), "FASTA invalido"; Path(sys.argv[2]).write_bytes(data)' \
	    "$<" "$@.tmp"
	mv "$@.tmp" "$@"


# QUAST Illumina com referencia

results/evaluation/illumina/quast_reference/report.tsv \
results/evaluation/illumina/quast_reference/report.html &: \
    results/assembly/illumina/contigs.fasta \
    data/reference/GCA_018093205.1.fasta
	mkdir -p results/evaluation/illumina/quast_reference
	PATH="/opt/quast/bin:$$PATH" /opt/quast/bin/quast.py \
	    results/assembly/illumina/contigs.fasta \
	    --reference data/reference/GCA_018093205.1.fasta \
	    --threads 2 \
	    --min-contig 0 \
	    --labels Illumina \
	    --output-dir results/evaluation/illumina/quast_reference


# Download dos reads Nanopore

data/SRR13745250_1.fastq.gz:
	mkdir -p data
	curl -fL --retry 3 -o "$@.tmp" \
	    'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/050/SRR13745250/SRR13745250_1.fastq.gz'
	gzip -t "$@.tmp"
	mv "$@.tmp" "$@"


# NanoPlot dos reads Nanopore brutos

results/qc/nanopore/raw/NanoStats.txt \
results/qc/nanopore/raw/NanoPlot-report.html \
results/qc/nanopore/raw/Non_weightedHistogramReadlength.html \
results/qc/nanopore/raw/LengthvsQualityScatterPlot_dot.html \
results/qc/nanopore/raw/Yield_By_Length.html &: \
    data/SRR13745250_1.fastq.gz
	mkdir -p results/qc/nanopore/raw
	PATH="/opt/nanopore/bin:$$PATH" /opt/nanopore/bin/NanoPlot \
	    --fastq "$<" \
	    --threads 2 \
	    --loglength \
	    --no_static \
	    --outdir results/qc/nanopore/raw


# Filtragem Nanopore: comprimento minimo de 1000 bp

data/SRR13745250_min1000.fastq.gz: data/SRR13745250_1.fastq.gz
	PATH="/opt/nanopore/bin:$$PATH" /opt/nanopore/bin/filtlong \
	    --min_length 1000 "$<" > "$@.fastq.tmp"
	gzip -c "$@.fastq.tmp" > "$@.tmp"
	gzip -t "$@.tmp"
	mv "$@.tmp" "$@"
	rm "$@.fastq.tmp"


# NanoPlot dos reads Nanopore filtrados

results/qc/nanopore/filtered/NanoStats.txt \
results/qc/nanopore/filtered/NanoPlot-report.html \
results/qc/nanopore/filtered/Non_weightedHistogramReadlength.html \
results/qc/nanopore/filtered/LengthvsQualityScatterPlot_dot.html \
results/qc/nanopore/filtered/Yield_By_Length.html &: \
    data/SRR13745250_min1000.fastq.gz
	mkdir -p results/qc/nanopore/filtered
	PATH="/opt/nanopore/bin:$$PATH" /opt/nanopore/bin/NanoPlot \
	    --fastq "$<" \
	    --threads 2 \
	    --loglength \
	    --no_static \
	    --outdir results/qc/nanopore/filtered


# Montagem Nanopore com Flye

results/assembly/nanopore/assembly.fasta: \
    data/SRR13745250_min1000.fastq.gz | \
    results/qc/nanopore/filtered/NanoStats.txt
	mkdir -p results/assembly
	PATH="/opt/nanopore/bin:$$PATH" /opt/nanopore/bin/flye \
	    --nano-raw "$<" \
	    --out-dir results/assembly/nanopore \
	    --genome-size 2.7m \
	    --threads 2

# QUAST Nanopore com referencia

results/evaluation/nanopore/quast_reference/report.tsv \
results/evaluation/nanopore/quast_reference/report.html &: \
    results/assembly/nanopore/assembly.fasta \
    data/reference/GCA_018093205.1.fasta
	mkdir -p results/evaluation/nanopore/quast_reference
	PATH="/opt/quast/bin:$$PATH" /opt/quast/bin/quast.py \
	    results/assembly/nanopore/assembly.fasta \
	    --reference data/reference/GCA_018093205.1.fasta \
	    --threads 2 \
	    --min-contig 0 \
	    --labels Nanopore \
	    --output-dir results/evaluation/nanopore/quast_reference


# BUSCO Nanopore

results/evaluation/nanopore/busco/short_summary.specific.bacillales_odb10.busco.txt: \
    results/assembly/nanopore/assembly.fasta \
    data/busco/bacillales_odb10/dataset.cfg
	mkdir -p results/evaluation/nanopore
	PATH="/opt/busco/bin:$$PATH" /opt/busco/bin/busco \
	    --in results/assembly/nanopore/assembly.fasta \
	    --out busco \
	    --out_path results/evaluation/nanopore \
	    --mode genome \
	    --lineage_dataset data/busco/bacillales_odb10 \
	    --cpu 2 \
	    --offline \
	    --force


# Anotacao Nanopore com Prokka

results/annotation/nanopore/nanopore.gff \
results/annotation/nanopore/nanopore.faa \
results/annotation/nanopore/nanopore.txt &: \
    results/assembly/nanopore/assembly.fasta
	mkdir -p results/annotation
	PATH="/opt/prokka/bin:$$PATH" /opt/prokka/bin/prokka \
	    --outdir results/annotation/nanopore \
	    --prefix nanopore \
	    --locustag NANOPORE \
	    --kingdom Bacteria \
	    --genus Staphylococcus \
	    --species aureus \
	    --cpus 2 \
	    --force \
	    "$<"


.PHONY: avaliar-nanopore

avaliar-nanopore: results/evaluation/nanopore/quast_reference/report.tsv \
    results/evaluation/nanopore/quast_reference/report.html \
    results/evaluation/nanopore/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/nanopore/nanopore.gff

all: avaliar-nanopore

# Copia da montagem para preparar o alinhamento

results/polishing/nanopore/draft.fasta: \
    results/assembly/nanopore/assembly.fasta
	mkdir -p results/polishing/nanopore
	cp "$<" "$@"


# Indice BWA-MEM2

results/polishing/nanopore/index.ok: \
    results/polishing/nanopore/draft.fasta
	PATH="/opt/polishing/bin:$$PATH" /opt/polishing/bin/bwa-mem2 \
	    index "$<"
	touch "$@"


# Alinhamento dos reads Illumina a montagem Nanopore

results/polishing/nanopore/illumina.sorted.bam: \
    results/polishing/nanopore/draft.fasta \
    results/polishing/nanopore/index.ok \
    data/SRR13745244_1_clean.fastq.gz \
    data/SRR13745244_2_clean.fastq.gz
	PATH="/opt/polishing/bin:$$PATH" /bin/bash -o pipefail -c '\
	    bwa-mem2 mem -t 2 \
	        results/polishing/nanopore/draft.fasta \
	        data/SRR13745244_1_clean.fastq.gz \
	        data/SRR13745244_2_clean.fastq.gz \
	    | samtools sort -@ 2 -m 256M -o "$@.tmp" -'
	mv "$@.tmp" "$@"

results/polishing/nanopore/illumina.sorted.bam.bai: \
    results/polishing/nanopore/illumina.sorted.bam
	/opt/polishing/bin/samtools index "$<" "$@"


# Polimento com Pilon

results/assembly/nanopore_pilon/polished.fasta: \
    results/polishing/nanopore/draft.fasta \
    results/polishing/nanopore/illumina.sorted.bam \
    results/polishing/nanopore/illumina.sorted.bam.bai
	mkdir -p results/assembly/nanopore_pilon
	PATH="/opt/polishing/bin:$$PATH" \
	    _JAVA_OPTIONS="-Xmx4g" /opt/polishing/bin/pilon \
	    --genome results/polishing/nanopore/draft.fasta \
	    --frags results/polishing/nanopore/illumina.sorted.bam \
	    --outdir results/assembly/nanopore_pilon \
	    --output polished \
	    --fix bases \
	    --changes

.PHONY: polir-nanopore

polir-nanopore: results/assembly/nanopore_pilon/polished.fasta

all: results/assembly/nanopore_pilon/polished.fasta

# QUAST da montagem polida

results/evaluation/nanopore_pilon/quast_reference/report.tsv \
results/evaluation/nanopore_pilon/quast_reference/report.html &: \
    results/assembly/nanopore_pilon/polished.fasta \
    data/reference/GCA_018093205.1.fasta
	mkdir -p results/evaluation/nanopore_pilon/quast_reference
	PATH="/opt/quast/bin:$$PATH" /opt/quast/bin/quast.py \
	    results/assembly/nanopore_pilon/polished.fasta \
	    --reference data/reference/GCA_018093205.1.fasta \
	    --threads 2 \
	    --min-contig 0 \
	    --labels Nanopore-polished \
	    --output-dir results/evaluation/nanopore_pilon/quast_reference


# BUSCO da montagem polida

results/evaluation/nanopore_pilon/busco/short_summary.specific.bacillales_odb10.busco.txt: \
    results/assembly/nanopore_pilon/polished.fasta \
    data/busco/bacillales_odb10/dataset.cfg
	mkdir -p results/evaluation/nanopore_pilon
	PATH="/opt/busco/bin:$$PATH" /opt/busco/bin/busco \
	    --in results/assembly/nanopore_pilon/polished.fasta \
	    --out busco \
	    --out_path results/evaluation/nanopore_pilon \
	    --mode genome \
	    --lineage_dataset data/busco/bacillales_odb10 \
	    --cpu 2 \
	    --offline \
	    --force


# Anotacao da montagem polida

results/annotation/nanopore_pilon/nanopore_pilon.gff \
results/annotation/nanopore_pilon/nanopore_pilon.faa \
results/annotation/nanopore_pilon/nanopore_pilon.txt &: \
    results/assembly/nanopore_pilon/polished.fasta
	mkdir -p results/annotation
	PATH="/opt/prokka/bin:$$PATH" /opt/prokka/bin/prokka \
	    --outdir results/annotation/nanopore_pilon \
	    --prefix nanopore_pilon \
	    --locustag NPPILON \
	    --kingdom Bacteria \
	    --genus Staphylococcus \
	    --species aureus \
	    --cpus 2 \
	    --force \
	    "$<"


.PHONY: avaliar-nanopore-pilon

avaliar-nanopore-pilon: results/evaluation/nanopore_pilon/quast_reference/report.tsv \
    results/evaluation/nanopore_pilon/quast_reference/report.html \
    results/evaluation/nanopore_pilon/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/nanopore_pilon/nanopore_pilon.gff

all: avaliar-nanopore-pilon

# Montagem hibrida: Illumina e Nanopore

results/assembly/hybrid/contigs.fasta: \
    data/SRR13745244_1_clean.fastq.gz \
    data/SRR13745244_2_clean.fastq.gz \
    data/SRR13745250_min1000.fastq.gz
	mkdir -p results/assembly
	PATH="/opt/spades/bin:$$PATH" /opt/spades/bin/spades.py \
	    --isolate \
	    -1 data/SRR13745244_1_clean.fastq.gz \
	    -2 data/SRR13745244_2_clean.fastq.gz \
	    --nanopore data/SRR13745250_min1000.fastq.gz \
	    -t 2 -m 4 \
	    -o results/assembly/hybrid

.PHONY: montar-hibrida

montar-hibrida: results/assembly/hybrid/contigs.fasta

all: results/assembly/hybrid/contigs.fasta

results/evaluation/hybrid/quast_reference/report.tsv \
results/evaluation/hybrid/quast_reference/report.html &: \
    results/assembly/hybrid/contigs.fasta \
    data/reference/GCA_018093205.1.fasta
	mkdir -p results/evaluation/hybrid/quast_reference
	PATH="/opt/quast/bin:$$PATH" /opt/quast/bin/quast.py \
	    "$<" \
	    --reference data/reference/GCA_018093205.1.fasta \
	    --threads 2 \
	    --min-contig 0 \
	    --labels Hybrid \
	    --output-dir results/evaluation/hybrid/quast_reference

results/evaluation/hybrid/busco/short_summary.specific.bacillales_odb10.busco.txt: \
    results/assembly/hybrid/contigs.fasta \
    data/busco/bacillales_odb10/dataset.cfg
	mkdir -p results/evaluation/hybrid
	PATH="/opt/busco/bin:$$PATH" /opt/busco/bin/busco \
	    --in "$<" \
	    --out busco \
	    --out_path results/evaluation/hybrid \
	    --mode genome \
	    --lineage_dataset data/busco/bacillales_odb10 \
	    --cpu 2 \
	    --offline \
	    --force

results/annotation/hybrid/hybrid.gff \
results/annotation/hybrid/hybrid.faa \
results/annotation/hybrid/hybrid.txt &: \
    results/assembly/hybrid/contigs.fasta
	mkdir -p results/annotation
	PATH="/opt/prokka/bin:$$PATH" /opt/prokka/bin/prokka \
	    --outdir results/annotation/hybrid \
	    --prefix hybrid \
	    --locustag HYBRID \
	    --kingdom Bacteria \
	    --genus Staphylococcus \
	    --species aureus \
	    --cpus 2 \
	    --force \
	    "$<"

.PHONY: avaliar-hibrida

avaliar-hibrida: \
    results/evaluation/hybrid/quast_reference/report.tsv \
    results/evaluation/hybrid/quast_reference/report.html \
    results/evaluation/hybrid/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/hybrid/hybrid.gff \
    results/annotation/hybrid/hybrid.faa \
    results/annotation/hybrid/hybrid.txt

all: avaliar-hibrida

results/evaluation/reference/quast/report.tsv: \
    data/reference/GCA_018093205.1.fasta
	mkdir -p results/evaluation/reference/quast
	PATH="/opt/quast/bin:$$PATH" /opt/quast/bin/quast.py \
	    "$<" \
	    --threads 2 \
	    --min-contig 0 \
	    --labels Reference \
	    --output-dir results/evaluation/reference/quast

results/evaluation/reference/busco/short_summary.specific.bacillales_odb10.busco.txt: \
    data/reference/GCA_018093205.1.fasta \
    data/busco/bacillales_odb10/dataset.cfg
	mkdir -p results/evaluation/reference
	PATH="/opt/busco/bin:$$PATH" /opt/busco/bin/busco \
	    --in "$<" \
	    --out busco \
	    --out_path results/evaluation/reference \
	    --mode genome \
	    --lineage_dataset data/busco/bacillales_odb10 \
	    --cpu 2 \
	    --offline \
	    --force

results/annotation/reference/reference.gff \
results/annotation/reference/reference.faa \
results/annotation/reference/reference.txt &: \
    data/reference/GCA_018093205.1.fasta
	mkdir -p results/annotation
	PATH="/opt/prokka/bin:$$PATH" /opt/prokka/bin/prokka \
	    --outdir results/annotation/reference \
	    --prefix reference \
	    --locustag REF \
	    --kingdom Bacteria \
	    --genus Staphylococcus \
	    --species aureus \
	    --cpus 2 \
	    --force \
	    "$<"

.PHONY: avaliar-referencia

avaliar-referencia: \
    results/evaluation/reference/quast/report.tsv \
    results/evaluation/reference/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/reference/reference.gff \
    results/annotation/reference/reference.faa \
    results/annotation/reference/reference.txt

all: avaliar-referencia

resultados.tsv results/evaluation/comparacao_completa.tsv &: \
    scripts/resultados.py \
    results/evaluation/illumina/quast_reference/report.tsv \
    results/evaluation/nanopore/quast_reference/report.tsv \
    results/evaluation/hybrid/quast_reference/report.tsv \
    results/evaluation/reference/quast/report.tsv \
    results/evaluation/nanopore_pilon/quast_reference/report.tsv \
    results/evaluation/illumina/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/evaluation/nanopore/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/evaluation/hybrid/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/evaluation/reference/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/evaluation/nanopore_pilon/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/illumina/illumina.gff \
    results/annotation/nanopore/nanopore.gff \
    results/annotation/hybrid/hybrid.gff \
    results/annotation/reference/reference.gff \
    results/annotation/nanopore_pilon/nanopore_pilon.gff
	/opt/report/bin/python scripts/resultados.py

.PHONY: tabela

tabela: resultados.tsv results/evaluation/comparacao_completa.tsv

all: tabela

deliverables/genome.fasta.gz deliverables/genome.gff.gz &: \
    scripts/preparar_entrega.py \
    results/assembly/nanopore_pilon/polished.fasta \
    results/annotation/nanopore_pilon/nanopore_pilon.gff
	/opt/report/bin/python scripts/preparar_entrega.py

deliverables/resultados.tsv: resultados.tsv
	mkdir -p deliverables
	cp "$<" "$@"

.PHONY: preparar-entrega

preparar-entrega: \
    deliverables/genome.fasta.gz \
    deliverables/genome.gff.gz \
    deliverables/resultados.tsv

all: preparar-entrega

# Relatorio final

deliverables/relatorio.pdf: report/relatorio.ipynb \
    config/illumina_fastp.mk workflow.def resultados.tsv \
    results/evaluation/comparacao_completa.tsv \
    results/qc/illumina/fastp.json \
    results/qc/illumina/SRR13745244_1_clean_fastqc.html \
    results/qc/illumina/SRR13745244_2_clean_fastqc.html \
    results/qc/illumina/SRR13745244_1_fastqc.html \
    results/qc/illumina/SRR13745244_2_fastqc.html \
    $(foreach stage,raw filtered,$(addprefix results/qc/nanopore/$(stage)/,Non_weightedHistogramReadlength.html LengthvsQualityScatterPlot_dot.html Yield_By_Length.html)) \
    $(foreach sample,illumina nanopore hybrid nanopore_pilon,results/evaluation/$(sample)/quast_reference/report.tsv)
	/opt/report/bin/python -c 'import json; n=json.load(open("report/relatorio.ipynb")); [exec(compile("".join(c["source"]), "report/relatorio.ipynb", "exec"), globals()) for c in n["cells"] if c["cell_type"] == "code"]'

.PHONY: relatorio
relatorio: deliverables/relatorio.pdf
all: relatorio
