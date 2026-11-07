.DELETE_ON_ERROR:

all: data/SRR13745244_1.fastq.gz data/SRR13745244_2.fastq.gz

data/SRR13745244_1.fastq.gz:
	mkdir -p data
	curl -f -o data/SRR13745244_1.fastq.gz 'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/044/SRR13745244/SRR13745244_1.fastq.gz'

data/SRR13745244_2.fastq.gz:
	mkdir -p data
	curl -f -o data/SRR13745244_2.fastq.gz 'https://ftp.sra.ebi.ac.uk/vol1/fastq/SRR137/044/SRR13745244/SRR13745244_2.fastq.gz'
