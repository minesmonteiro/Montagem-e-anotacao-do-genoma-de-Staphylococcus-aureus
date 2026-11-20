.DELETE_ON_ERROR:
.DEFAULT_GOAL := all

include config/illumina_fastp.mk

.PHONY: all qc

all: results/qc/illumina/multiqc_report.html \
     results/assembly/illumina/contigs.fasta

qc: results/qc/illumina/multiqc_report.html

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

results/qc/illumina/raw_validation.ok: \
    data/SRR13745244_1.fastq.gz \
    data/SRR13745244_2.fastq.gz
	mkdir -p results/qc/illumina
	gzip -t $^
	/opt/fastq-utils/bin/fastq_info $^
	touch "$@"

results/qc/illumina/%_fastqc.html results/qc/illumina/%_fastqc.zip &: \
    data/%.fastq.gz
	mkdir -p results/qc/illumina
	fastqc -o results/qc/illumina "$<"

results/qc/illumina/SRR13745244_1_fastqc.html \
results/qc/illumina/SRR13745244_1_fastqc.zip \
results/qc/illumina/SRR13745244_2_fastqc.html \
results/qc/illumina/SRR13745244_2_fastqc.zip: | \
    results/qc/illumina/raw_validation.ok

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

results/qc/illumina/multiqc_report.html: \
    workflow.def \
    results/qc/illumina/SRR13745244_1_fastqc.zip \
    results/qc/illumina/SRR13745244_2_fastqc.zip \
    results/qc/illumina/SRR13745244_1_clean_fastqc.zip \
    results/qc/illumina/SRR13745244_2_clean_fastqc.zip
	/opt/multiqc/bin/multiqc -f -m fastqc \
	    -o results/qc/illumina results/qc/illumina

results/assembly/illumina/contigs.fasta: \
    data/SRR13745244_1_clean.fastq.gz \
    data/SRR13745244_2_clean.fastq.gz | \
    results/qc/illumina/multiqc_report.html
	micromamba run -p /opt/spades spades.py --isolate \
	    -1 data/SRR13745244_1_clean.fastq.gz \
	    -2 data/SRR13745244_2_clean.fastq.gz \
	    -t 2 -m 4 \
	    -o results/assembly/illumina

results/evaluation/illumina/quast/report.tsv: results/assembly/illumina/contigs.fasta
	/opt/quast/bin/quast.py "$<" \
	    --threads 2 \
	    --min-contig 0 \
	    --labels Illumina \
	    --output-dir results/evaluation/illumina/quast

all: results/evaluation/illumina/quast/report.tsv

data/busco/bacillales_odb10/dataset.cfg:
	mkdir -p data/busco
	curl -fL --retry 3 \
	    -o data/busco/bacillales_odb10.tar.gz.tmp \
	    'https://busco-data.ezlab.org/v5/data/lineages/bacillales_odb10.2024-01-08.tar.gz'
	tar -xzf data/busco/bacillales_odb10.tar.gz.tmp -C data/busco
	rm data/busco/bacillales_odb10.tar.gz.tmp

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

all: results/evaluation/illumina/busco/short_summary.specific.bacillales_odb10.busco.txt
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

results/evaluation/illumina/resumo.tsv: \
    results/evaluation/illumina/quast/report.tsv \
    results/evaluation/illumina/busco/short_summary.specific.bacillales_odb10.busco.txt \
    results/annotation/illumina/illumina.gff \
    scripts/resumo_illumina.py
	/opt/report/bin/python scripts/resumo_illumina.py

.PHONY: avaliar-illumina

avaliar-illumina: results/evaluation/illumina/resumo.tsv

all: results/evaluation/illumina/resumo.tsv
