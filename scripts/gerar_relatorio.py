"""Relatório reprodutível: ler métricas existentes, sem executar análises."""
import csv
import json
import re
from pathlib import Path
from xml.sax.saxutils import escape

from reportlab.graphics.shapes import Drawing, Rect, String, Line
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, PageBreak,
    KeepTogether,
)

ROOT = Path(__file__).resolve().parents[1]
BLUE = colors.HexColor('#174E62')
TEAL = colors.HexColor('#238B86')
GRAY = colors.HexColor('#53616B')
LIGHT = colors.HexColor('#EDF4F6')
WIDTH = A4[0] - 96
SAMPLES = [
    ('Illumina-only', 'illumina', 'Illumina'),
    ('Nanopore-only', 'nanopore', 'Nanopore'),
    ('Hybrid', 'hybrid', 'Híbrida'),
    ('Nanopore-polished', 'nanopore_pilon', 'Nanopore + Pilon'),
]
REF = 'GCA_018093205.1'
PARAMS = [
    ('Tamanho_Genoma_bp', 'Tamanho (bp)'),
    ('Num_Contigs', 'Número de contigs'),
    ('N50_bp', 'N50 (bp)'),
    ('GC_percent', 'GC (%)'),
    ('BUSCO_Complete_percent', 'BUSCO completo (%)'),
    ('Num_CDSs', 'CDS previstos'),
]


def tsv(path):
    with path.open(encoding='utf-8') as handle:
        rows = list(csv.reader(handle, delimiter='\t'))
    if not rows:
        raise ValueError(f'Tabela vazia: {path}')
    return rows


def number(value):
    return float(str(value).replace(',', '.'))


def fmt(value, decimals=None):
    n = number(value)
    if decimals is None:
        decimals = 0 if n.is_integer() else 2
    return f'{n:,.{decimals}f}'.replace(',', '_').replace('.', ',').replace('_', ' ')


def read_inputs():
    rows = tsv(ROOT / 'results/evaluation/comparacao_completa.tsv')
    metrics = {r[0]: dict(zip(rows[0][1:], r[1:])) for r in rows[1:]}
    required = [x[0] for x in SAMPLES] + [REF]
    for key, _ in PARAMS:
        for name in required:
            number(metrics[key][name])
    main = tsv(ROOT / 'resultados.tsv')
    expected = ['Parâmetro', 'Illumina-only', 'Nanopore-only', 'Hybrid', REF]
    if main[0] != expected or [r[0] for r in main[1:]] != [p[0] for p in PARAMS]:
        raise ValueError('O formato de resultados.tsv difere do enunciado.')
    for row in main[1:]:
        for name, value in zip(main[0][1:], row[1:]):
            if value != metrics[row[0]][name]:
                raise ValueError('As duas tabelas comparativas estão inconsistentes.')
    quast = {}
    for name, folder, _ in SAMPLES:
        path = ROOT / f'results/evaluation/{folder}/quast_reference/report.tsv'
        quast[name] = {r[0]: r[1] for r in tsv(path) if len(r) >= 2}
        for k in ['Genome fraction (%)', '# misassemblies', '# local misassemblies',
                  '# mismatches per 100 kbp', '# indels per 100 kbp']:
            number(quast[name][k])
    fastp = json.loads((ROOT / 'results/qc/illumina/fastp.json').read_text())
    cfg = json.loads((ROOT / 'config/relatorio.json').read_text())
    return metrics, quast, fastp, cfg


STYLES = getSampleStyleSheet()
STYLES.add(ParagraphStyle('TitlePT', fontName='Helvetica-Bold', fontSize=22,
                          leading=27, textColor=BLUE, spaceAfter=16))
STYLES.add(ParagraphStyle('SectionPT', fontName='Helvetica-Bold', fontSize=14,
                          leading=18, textColor=BLUE, spaceBefore=10, spaceAfter=9))
STYLES.add(ParagraphStyle('BodyPT', fontName='Helvetica', fontSize=10,
                          leading=14, spaceAfter=9))
STYLES.add(ParagraphStyle('SmallPT', fontName='Helvetica', fontSize=8,
                          leading=11, spaceAfter=6, textColor=GRAY))
STYLES.add(ParagraphStyle('CellPT', fontName='Helvetica', fontSize=7.4, leading=10))
STYLES.add(ParagraphStyle('HeadPT', fontName='Helvetica-Bold', fontSize=7.5,
                          leading=10, textColor=colors.white))


def p(text, style='BodyPT'):
    return Paragraph(text, STYLES[style])


def heading(text):
    return p(text, 'SectionPT')


def table(rows, widths):
    cells = [[p(escape(str(v)), 'HeadPT' if i == 0 else 'CellPT')
              for v in row] for i, row in enumerate(rows)]
    out = Table(cells, colWidths=widths, repeatRows=1, hAlign='LEFT')
    out.setStyle(TableStyle([
        ('BACKGROUND', (0, 0), (-1, 0), BLUE),
        ('ROWBACKGROUNDS', (0, 1), (-1, -1), [colors.white, LIGHT]),
        ('VALIGN', (0, 0), (-1, -1), 'TOP'),
        ('LEFTPADDING', (0, 0), (-1, -1), 6),
        ('RIGHTPADDING', (0, 0), (-1, -1), 6),
        ('TOPPADDING', (0, 0), (-1, -1), 7),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 7),
        ('LINEBELOW', (0, -1), (-1, -1), .4, colors.HexColor('#CAD8DD')),
    ]))
    return out


def metric_table(metrics, names, labels):
    rows = [['Parâmetro', *labels]]
    for key, label in PARAMS:
        dec = 2 if key == 'GC_percent' else 1 if key == 'BUSCO_Complete_percent' else 0
        rows.append([label, *(fmt(metrics[key][n], dec) for n in names)])
    return table(rows, [119] + [(WIDTH-119)/len(names)]*len(names))


def bars(title, values, maximum=None, percent=False):
    """Figura vetorial, com valores extraídos de QUAST ou BUSCO."""
    d = Drawing(WIDTH, 156)
    d.add(String(0, 143, title, fontName='Helvetica-Bold', fontSize=10, fillColor=BLUE))
    left, right, bottom, step = 123, WIDTH-54, 18, 25
    top = maximum or max(v for _, v in values)*1.05
    for i, (label, value) in enumerate(values):
        y = bottom + (len(values)-1-i)*step
        d.add(String(0, y+3, label, fontName='Helvetica', fontSize=8))
        d.add(Rect(left, y, right-left, 14, fillColor=LIGHT, strokeColor=None))
        d.add(Rect(left, y, (right-left)*value/top, 14, fillColor=TEAL, strokeColor=None))
        text = fmt(value, 1 if percent else 0) + ('%' if percent else '')
        d.add(String(right+5, y+3, text, fontName='Helvetica', fontSize=8))
    return d


def footer(canvas, doc):
    canvas.saveState()
    canvas.setStrokeColor(colors.HexColor('#CAD8DD'))
    canvas.line(48, 41, A4[0]-48, 41)
    canvas.setFont('Helvetica', 8)
    canvas.setFillColor(GRAY)
    canvas.drawString(48, 28, 'SGM 2026/2027 | Staphylococcus aureus CI/BAC/25/13/W')
    canvas.drawRightString(A4[0]-48, 28, str(doc.page))
    canvas.restoreState()


def software_rows():
    text = (ROOT / 'workflow.def').read_text()
    names = ['fastqc', 'fastp', 'fastq_utils', 'multiqc', 'spades', 'flye',
             'nanoplot', 'filtlong', 'quast', 'busco', 'prokka', 'bwa-mem2',
             'samtools', 'pilon', 'reportlab']
    found = []
    for name in names:
        matches = sorted(set(re.findall(r'(?<![\w-])' + re.escape(name) + r'=([\w.+-]+)', text)))
        if not matches:
            raise ValueError(f'Versão fixada de {name} não encontrada em workflow.def')
        found.append((name, ', '.join(matches)))
    rows = [['Ferramenta', 'Versão fixada', 'Ferramenta', 'Versão fixada']]
    for i in range(0, len(found), 2):
        a = found[i]
        b = found[i+1] if i+1 < len(found) else ('', '')
        rows.append([*a, *b])
    return rows


def main():
    m, q, fastp, cfg = read_inputs()
    def v(key, sample):
        return number(m[key][sample])
    il, na, hy, po = 'Illumina-only', 'Nanopore-only', 'Hybrid', 'Nanopore-polished'
    before = fastp['summary']['before_filtering']
    after = fastp['summary']['after_filtering']
    counts_before, counts_after = before['total_reads'], after['total_reads']
    retained = 100*counts_after/counts_before
    ratio = v('N50_bp', hy)/v('N50_bp', il)
    decrease = 100*(1-v('Num_Contigs', hy)/v('Num_Contigs', il))
    indel_decrease = 100*(1-number(q[po]['# indels per 100 kbp'])/number(q[na]['# indels per 100 kbp']))
    ref_delta = v('Tamanho_Genoma_bp', po)-v('Tamanho_Genoma_bp', REF)
    bests = [n for n in [il, na, hy] if v('BUSCO_Complete_percent', n) == max(v('BUSCO_Complete_percent', k) for k in [il, na, hy])]
    config_text = (ROOT/'config/illumina_fastp.mk').read_text()
    def param(name):
        match = re.search(r'^\s*'+name+r'\s*(?::=|=)\s*(\d+)', config_text, re.M)
        if not match:
            raise ValueError(f'Parâmetro não encontrado: {name}')
        return match.group(1)
    story = []
    story += [p('Montagem e anotação<br/>de um genoma bacteriano', 'TitlePT'),
              p('<i>Staphylococcus aureus</i> CI/BAC/25/13/W', 'SectionPT'),
              p('Sequenciação de Genomas e Metagenómica | 2026/2027', 'SmallPT'), Spacer(1, 14)]
    for author in cfg['autores']:
        story.append(p(escape(author['nome'])+'<br/>'+escape(author['email'])))
    if any('PÔR' in a['nome'] or 'PÔR' in a['email'] for a in cfg['autores']):
        story.append(p('<b>Rascunho: preencher os nomes e emails em config/relatorio.json antes da entrega.</b>'))
    story += [heading('1. Introdução'), p(
        'Este trabalho compara a reconstrução do genoma de um isolado bacteriano com reads curtos '
        'Illumina, reads longos Oxford Nanopore e uma montagem híbrida. Foi também avaliada uma '
        'montagem Nanopore posteriormente polida com Illumina, para distinguir continuidade '
        'estrutural de precisão da sequência. Os dados públicos são SRR13745244 e SRR13745250; '
        'a referência é GCA_018093205.1 [1].'), p(
        'O objetivo foi produzir um workflow automático e comparar tamanho, número de contigs, '
        'N50, composição GC, completude BUSCO e CDS previstos. A avaliação por alinhamento à '
        'referência complementa estas métricas: uma sequência contínua pode ainda conter erros '
        'de bases, e um BUSCO elevado não garante a recuperação de todos os elementos genéticos.'),
        heading('Estratégia de análise'), p(
        'Download e validação → controlo de qualidade → filtragem → montagem → avaliação e '
        'anotação → tabelas comparativas → seleção da montagem → ficheiros finais e relatório.'
        .replace('→', '/')),
        p('As tabelas e os gráficos deste documento são gerados por scripts/gerar_relatorio.py '
          'a partir dos ficheiros produzidos pelo workflow. Não se introduzem manualmente as '
          'métricas das montagens.'), PageBreak()]

    story += [heading('2. Métodos'), p(
        'O Makefile gere as dependências e é invocado por go.sh dentro do container Apptainer. '
        'data/ contém reads, referência e a base BUSCO; config/ contém parâmetros; scripts/ contém '
        'o processamento de resultados; results/ reúne QC, montagens, avaliações e anotações; '
        'deliverables/ contém a montagem selecionada, anotação, tabela e este PDF. '
        'workflow.def define o ambiente e as versões.'),
        table(software_rows(), [134,115,134,WIDTH-383]), Spacer(1, 12), p(
        'Os FASTQ Illumina são validados com gzip e fastq_info; FastQC e MultiQC permitem '
        'comparar os dados antes e depois da filtragem. O fastp deteta adaptadores paired-end e '
        f'corta as caudas numa janela de {param("ILLUMINA_TAIL_WINDOW")} bases, com qualidade média '
        f'mínima {param("ILLUMINA_TAIL_QUAL")}; os parâmetros de qualidade e comprimento mínimo '
        f'são {param("ILLUMINA_MIN_QUAL")} e {param("ILLUMINA_MIN_LENGTH")} bp. '
        'Os valores efetivos são lidos de config/illumina_fastp.mk.'), p(
        'Nos reads Nanopore, NanoPlot é utilizado antes e depois do Filtlong (--min_length 1000). '
        'Este filtro remove reads curtos; não é uma correção de bases nem aplica um limiar explícito '
        'de qualidade. A escolha do comprimento segue o processamento descrito no artigo [1].'), p(
        'SPAdes --isolate monta Illumina; na abordagem híbrida recebe adicionalmente os reads '
        'Nanopore filtrados através de --nanopore. Os long reads ajudam a resolver repetições [2]. '
        'Flye --nano-raw monta os reads longos, com tamanho esperado de 2,7 Mb. '
        'As montagens usam dois threads; SPAdes tem limite de memória de 4 GB.'), p(
        'A abordagem adicional alinha os reads Illumina filtrados à montagem Flye com BWA-MEM2, '
        'ordena e indexa o BAM com samtools e executa uma ronda de Pilon (--fix bases; heap Java '
        'de 4 GB). Esta abordagem usa as duas tecnologias e não é designada Nanopore-only [5].'),
        PageBreak()]

    story += [heading('Métodos de avaliação e anotação'), p(
        'QUAST calcula as estatísticas de contiguidade e os alinhamentos à referência, com '
        '--min-contig 0 e dois threads. O mesmo limiar é aplicado a todas as montagens. '
        'A tabela conta, assim, também contigs muito curtos; aumentar o limiar mudaria a contagem. '
        'A referência é descarregada programaticamente pelo NCBI Datasets e avaliada sem a alinhar '
        'a si própria.'), p(
        'BUSCO é executado em modo genome com bacillales_odb10 (2024-01-08), obtido automaticamente '
        'pelo workflow. O resultado expressa a recuperação de marcadores conservados [3]. '
        'Prokka anota todas as montagens e a referência com os mesmos parâmetros taxonómicos. '
        'O número de CDS é contado nas features CDS do GFF, antes da secção FASTA [4].'),
        heading('3. Resultados'), p(
        f'O fastp reteve {fmt(counts_after)} de {fmt(counts_before)} reads Illumina '
        f'({fmt(retained, 2)}%). Estes valores contam reads individuais, não pares. '
        f'O total de bases após a filtragem foi {fmt(after["total_bases"])}. '
        'Os relatórios FastQC/MultiQC e NanoPlot permanecem em results/qc/ para inspeção detalhada.'),
        p('<b>Tabela 1.</b> Comparação exigida no enunciado, lida de resultados.tsv. '
          'A referência é apresentada com a sua reanotação Prokka.'),
        metric_table(m, [il,na,hy,REF], ['Illumina-only','Nanopore-only','Hybrid','Referência']),
        Spacer(1, 15), p('<b>Tabela 2.</b> Efeito do polimento. Nanopore + Pilon é uma abordagem '
                        'adicional e utiliza reads Illumina.'),
        metric_table(m, [na,po,REF], ['Nanopore-only','Nanopore + Pilon','Referência']), PageBreak()]

    story += [heading('Resultados: avaliação com referência'),
        p('<b>Tabela 3.</b> Métricas extraídas dos relatórios QUAST com referência. '
          'As diferenças são relativas à sequência publicada; o alinhamento não prova, por si só, '
          'a origem de cada discrepância.'),
        table([['Métrica','Illumina','Nanopore','Híbrida','Nanopore + Pilon']] + [
            [label, *(fmt(q[n][key], decimals) for n,_,_ in SAMPLES)]
            for key,label,decimals in [
                ('Genome fraction (%)','Referência coberta (%)',3),
                ('# misassemblies','Erros extensos',0),
                ('# local misassemblies','Erros locais',0),
                ('# mismatches per 100 kbp','Diferenças de bases / 100 kb',2),
                ('# indels per 100 kbp','Indels / 100 kb',2),
            ]], [139]+[(WIDTH-139)/4]*4), Spacer(1,16),
        bars('Figura 1. N50 das montagens (kb)',
             [(label,v('N50_bp',n)/1000) for n,_,label in SAMPLES]),
        p('Fonte: métricas N50 do QUAST. A escala é linear; maior N50 indica maior '
          'contiguidade, sem demonstrar isoladamente maior precisão.', 'SmallPT'),
        bars('Figura 2. Completude BUSCO (%)',
             [(label,v('BUSCO_Complete_percent',n)) for n,_,label in SAMPLES],100,True),
        p('Fonte: resumos BUSCO consolidados na tabela comparativa. As figuras são '
          'recriadas automaticamente a partir das métricas dos programas, sem capturas de ecrã.', 'SmallPT'),
        PageBreak()]

    story += [heading('4. Discussão'), heading('4.1. Consistência com o genoma publicado'), p(
        'O artigo descreve um cromossoma de 2 719 347 bp e um plasmídio de 1 533 bp, obtidos '
        'com Unicycler 0.4.8, e utiliza PGAP para anotação [1]. '
        f'A montagem selecionada, Nanopore + Pilon, tem {fmt(v("Tamanho_Genoma_bp",po))} bp '
        f'e difere em {fmt(abs(ref_delta))} bp do comprimento total da referência. '
        'A proximidade dos comprimentos não demonstra identidade da sequência nem recuperação '
        'de ambos os replicões.'), p(
        f'Na avaliação QUAST, esta montagem cobre {fmt(q[po]["Genome fraction (%)"],3)}% da referência, '
        f'com {fmt(q[po]["# mismatches per 100 kbp"],2)} diferenças de bases e '
        f'{fmt(q[po]["# indels per 100 kbp"],2)} indels por 100 kb. '
        'Diferenças de montador, versões, filtragem e polimento podem contribuir para as '
        'discrepâncias. O número de CDS Prokka não deve ser equiparado diretamente aos genes '
        'reportados pelo PGAP no artigo; a reanotação da referência com Prokka permite uma '
        'comparação metodologicamente mais consistente.'),
        heading('4.2. Impacto quantitativo dos long reads'), p(
        f'A adição de Nanopore ao SPAdes reduziu os contigs de {fmt(v("Num_Contigs",il))} para '
        f'{fmt(v("Num_Contigs",hy))}, uma redução de {fmt(decrease,1)}%. '
        f'O N50 aumentou de {fmt(v("N50_bp",il))} para {fmt(v("N50_bp",hy))} bp '
        f'({fmt(ratio,2)} vezes). A cobertura da referência passou de '
        f'{fmt(q[il]["Genome fraction (%)"],3)}% para {fmt(q[hy]["Genome fraction (%)"],3)}%. '
        'A comparação utiliza os mesmos reads Illumina filtrados e o mesmo montador, '
        'pelo que evidencia o benefício da informação adicional dos reads longos.'), p(
        'Flye produziu uma montagem mais contínua, mas a troca de montador também contribui '
        'para essa diferença. A continuidade obtida apenas com Nanopore não assegurou uma '
        'anotação tão completa: o polimento com Illumina melhorou fortemente as métricas genéticas.'),
        heading('4.3. Repetições e fragmentação'), p(
        'Quando uma repetição é maior do que a informação que um read ou um par de reads consegue '
        'atravessar, o grafo de montagem pode admitir vários percursos. O montador pode interromper '
        'o contig para evitar uma ligação incorreta. Reads longos que atravessem a repetição e '
        'alcancem regiões únicas ajudam a escolher o percurso, explicando a melhoria observada '
        'na montagem híbrida. Cobertura desigual e erros de sequenciação também podem limitar '
        'a resolução; incluir long reads não garante automaticamente um genoma fechado.'), PageBreak()]

    story += [heading('4.4. Genoma fechado e análise comparativa'), p(
        'Um cromossoma contínuo facilita a comparação da ordem e orientação dos genes entre '
        'estirpes, a delimitação de regiões repetitivas e a análise de sintenia. Reduz também '
        'ambiguidades causadas por genes interrompidos nas extremidades de contigs. '
        'No entanto, um único contig não demonstra circularidade, precisão de todas as bases '
        'ou recuperação de todos os plasmídios.'), p(
        'O Flye classificou o contig original como circular no seu assembly_info.txt. '
        'Esta classificação é uma inferência do montador, não uma validação experimental. '
        'O polimento subsequente com Pilon melhora as bases, mas não constitui uma nova '
        'demonstração independente da circularidade.'),
        heading('4.5. Completude genética e efeito do polimento'), p(
        'Entre as três estratégias principais, a maior completude BUSCO foi observada em '
        f'{escape(" e ".join(bests))}, com {fmt(v("BUSCO_Complete_percent",bests[0]),1)}%. '
        f'A Nanopore-only apresentou {fmt(v("BUSCO_Complete_percent",na),1)}%, '
        f'enquanto o polimento elevou esse valor para {fmt(v("BUSCO_Complete_percent",po),1)}%. '
        'Portanto, não existe uma única ordenação de qualidade que possa ser obtida apenas '
        'pelo número de contigs.'), p(
        f'A taxa de indels diminuiu cerca de {fmt(indel_decrease,1)}% após Pilon. '
        f'O número de CDS passou de {fmt(v("Num_CDSs",na))} para {fmt(v("Num_CDSs",po))}, '
        f'próximo dos {fmt(v("Num_CDSs",REF))} CDS da referência reanotada. '
        'A combinação destes resultados é compatível com erros que interrompem grelhas de leitura '
        'e fragmentam previsões de genes na montagem não polida. Não foi feita uma verificação '
        'gene a gene que demonstre essa explicação para cada CDS.'), p(
        'BUSCO mede um conjunto de marcadores conservados. Um resultado de 100% não implica '
        'recuperação de todos os genes acessórios, plasmídios ou regiões intergénicas. '
        'Da mesma forma, números semelhantes de CDS não demonstram que se trata exatamente '
        'do mesmo conjunto de genes.'),
        heading('4.6. Seleção para entrega'), p(
        'Foi selecionada Nanopore + Pilon pelo compromisso entre continuidade, cobertura da '
        'referência e recuperação do conteúdo genético após polimento. A híbrida apresenta '
        'BUSCO ligeiramente superior e menor taxa de indels; a seleção não significa que a '
        'montagem polida seja superior em todas as métricas. A escolha privilegia a reconstrução '
        'contínua do cromossoma e mantém explicitamente as limitações de precisão e de recuperação '
        'do plasmídio.'), PageBreak()]

    story += [heading('4.7. Limitações'), p(
        'O plasmídio da referência não foi recuperado como replicão separado na montagem '
        'selecionada. Não se investigou por alinhamento específico dos reads se a sua ausência '
        'se deve à representação nos dados, à filtragem ou ao processo de montagem. Assim, não '
        'se conclui que o plasmídio estivesse biologicamente ausente da amostra.'), p(
        'Não foi aplicada remoção adicional dos pequenos contigs ricos em G identificados '
        'na montagem Illumina. As estatísticas conservam todos os contigs, com --min-contig 0. '
        'Não foi efetuada curadoria manual da anotação. Alertas de validação do Prokka, '
        'incluindo features curtas e sobreposições, limitam uma interpretação funcional definitiva.'), p(
        'Persistem diferenças de bases e indels relativamente à referência. Não foram realizados '
        'ensaios experimentais de validação nem uma investigação sistemática de cada discrepância. '
        'As conclusões aplicam-se a este isolado, às versões e aos parâmetros utilizados.'),
        heading('5. Conclusão'), p(
        f'A montagem híbrida melhorou a contiguidade face à Illumina-only, com aumento do N50 '
        f'de {fmt(ratio,2)} vezes. A Nanopore-only permitiu uma sequência contínua, mas apresentou '
        'menor completude genética e maior taxa de indels. O polimento com Illumina melhorou '
        'a precisão e a recuperação dos marcadores, sustentando a seleção de Nanopore + Pilon '
        'para entrega. Contiguidade, completude e precisão devem ser interpretadas em conjunto; '
        'a montagem selecionada não reproduz integralmente todos os replicões da referência.'),
        heading('Reprodução do relatório'), p(
        'Construção do ambiente: <font face="Courier">apptainer build workflow.sif workflow.def</font>. '
        'Execução completa: <font face="Courier">apptainer run workflow.sif</font>. '
        'Para atualizar apenas o relatório e as dependências necessárias: '
        '<font face="Courier">apptainer run workflow.sif relatorio</font>.'),
        p('Fontes numéricas: resultados.tsv; results/evaluation/comparacao_completa.tsv; '
          'results/evaluation/*/quast_reference/report.tsv; results/qc/illumina/fastp.json. '
          'Parâmetros e versões: config/illumina_fastp.mk e workflow.def.', 'SmallPT'),
        PageBreak()]
    story += [heading('Referências'),
        p('[1] Paredes C et al. (2021). Complete Genome Sequence of Staphylococcus aureus '
          'CI/BAC/25/13/W, Isolated from Contaminated Platelet Concentrates in England. '
          '<i>Microbiology Resource Announcements</i> 10:e00840-21. '
          '<link href="https://doi.org/10.1128/MRA.00840-21">doi:10.1128/MRA.00840-21</link>.'),
        p('[2] SPAdes Assembly Toolkit. Documentação: montagem híbrida e opções de execução. '
          '<link href="https://ablab.github.io/spades/hybrid.html">ablab.github.io/spades/hybrid.html</link>; '
          '<link href="https://ablab.github.io/spades/running.html">opções de execução</link>.'),
        p('[3] BUSCO. Guia do utilizador, interpretação das categorias de completude. '
          '<link href="https://busco.ezlab.org/busco_userguide">busco.ezlab.org/busco_userguide</link>.'),
        p('[4] Seemann T (2014). Prokka: rapid prokaryotic genome annotation. '
          '<i>Bioinformatics</i> 30:2068-2069. '
          '<link href="https://doi.org/10.1093/bioinformatics/btu153">doi:10.1093/bioinformatics/btu153</link>.'),
        p('[5] Walker BJ et al. (2014). Pilon: An Integrated Tool for Comprehensive Microbial '
          'Variant Detection and Genome Assembly Improvement. <i>PLoS ONE</i> 9:e112963. '
          '<link href="https://doi.org/10.1371/journal.pone.0112963">doi:10.1371/journal.pone.0112963</link>.'),
        p('[6] Gurevich A et al. (2013). QUAST: quality assessment tool for genome assemblies. '
          '<i>Bioinformatics</i> 29:1072-1075. '
          '<link href="https://doi.org/10.1093/bioinformatics/btt086">doi:10.1093/bioinformatics/btt086</link>.'),
        p('[7] Kolmogorov M et al. (2019). Assembly of long, error-prone reads using repeat graphs. '
          '<i>Nature Biotechnology</i> 37:540-546. '
          '<link href="https://doi.org/10.1038/s41587-019-0072-8">doi:10.1038/s41587-019-0072-8</link>.'),
        p('A documentação online pode descrever versões posteriores às usadas. Os parâmetros '
          'efetivamente executados são os do Makefile e as versões fixadas em workflow.def.', 'SmallPT')]
    dest = ROOT / 'deliverables/relatorio.pdf'
    dest.parent.mkdir(exist_ok=True)
    temp = dest.with_suffix('.pdf.tmp')
    doc = SimpleDocTemplate(str(temp), pagesize=A4, leftMargin=48, rightMargin=48,
                            topMargin=45, bottomMargin=55,
                            title='Montagem e anotação de Staphylococcus aureus',
                            author='; '.join(a['nome'] for a in cfg['autores']))
    doc.build(story, onFirstPage=footer, onLaterPages=footer)
    temp.replace(dest)
    print(f'Criado: {dest.relative_to(ROOT)}')


if __name__ == '__main__':
    main()
