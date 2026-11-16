.DELETE_ON_ERROR:

all: results/qc/illumina/SRR13745244_1_clean_fastqc.html \
     results/qc/illumina/SRR13745244_2_clean_fastqc.html \
     results/qc/illumina/multiqc_report.html

data/SRR13745244_1.fastq.gz:
	mkdir -p data
	curl -f -o data/SRR13745244_1.fastq.gz 'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/044/SRR13745244/SRR13745244_1.fastq.gz'

data/SRR13745244_2.fastq.gz:
	mkdir -p data
	curl -f -o data/SRR13745244_2.fastq.gz 'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/044/SRR13745244/SRR13745244_2.fastq.gz'

data/SRR13745244_1_clean.fastq.gz data/SRR13745244_2_clean.fastq.gz &: \
    data/SRR13745244_1.fastq.gz data/SRR13745244_2.fastq.gz | \
    results/qc/illumina/SRR13745244_1_fastqc.html \
    results/qc/illumina/SRR13745244_2_fastqc.html
	mkdir -p results/qc/illumina
	fastp --in1 data/SRR13745244_1.fastq.gz \
	    --in2 data/SRR13745244_2.fastq.gz \
	    --out1 data/SRR13745244_1_clean.fastq.gz \
	    --out2 data/SRR13745244_2_clean.fastq.gz \
	    --detect_adapter_for_pe --cut_tail \
	    --html results/qc/illumina/fastp.html \
	    --json results/qc/illumina/fastp.json

results/qc/illumina/%_fastqc.html results/qc/illumina/%_fastqc.zip &: \
    data/%.fastq.gz
	mkdir -p results/qc/illumina
	fastqc -o results/qc/illumina "$<"

results/qc/illumina/raw_validation.ok: \
    data/SRR13745244_1.fastq.gz data/SRR13745244_2.fastq.gz
	mkdir -p results/qc/illumina
	gzip -t $^
	/opt/fastq-utils/bin/fastq_info $^
	touch "$@"

results/qc/illumina/SRR13745244_1_fastqc.html \
results/qc/illumina/SRR13745244_1_fastqc.zip \
results/qc/illumina/SRR13745244_2_fastqc.html \
results/qc/illumina/SRR13745244_2_fastqc.zip: | results/qc/illumina/raw_validation.ok

results/qc/illumina/multiqc_report.html: \
    workflow.def \
    results/qc/illumina/SRR13745244_1_fastqc.zip \
    results/qc/illumina/SRR13745244_2_fastqc.zip \
    results/qc/illumina/SRR13745244_1_clean_fastqc.zip \
    results/qc/illumina/SRR13745244_2_clean_fastqc.zip
	/opt/multiqc/bin/multiqc -f -m fastqc -o results/qc/illumina results/qc/illumina

results/assembly/illumina/contigs.fasta: \
    data/SRR13745244_1_clean.fastq.gz \
    data/SRR13745244_2_clean.fastq.gz | \
    results/qc/illumina/multiqc_report.html
	micromamba run -p /opt/spades spades.py --isolate \
	    -1 data/SRR13745244_1_clean.fastq.gz \
	    -2 data/SRR13745244_2_clean.fastq.gz \
	    -t 2 -m 4 \
	    -o results/assembly/illumina
all: results/assembly/illumina/contigs.fasta
