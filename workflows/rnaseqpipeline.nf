/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
// Make the installed module definitions available inside this workflow
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { FASTQC as FASTQC_RAW } from '../modules/nf-core/fastqc/main'
include { FASTQC as FASTQC_TRIMMED} from '../modules/nf-core/fastqc/main'
include { TRIMGALORE } from '../modules/nf-core/trimgalore/main'
include { STAR_ALIGN } from '../modules/nf-core/star/align/main'
include { SALMON_QUANT } from '../modules/nf-core/salmon/quant/main'
include { MULTIQC } from '../modules/nf-core/multiqc/main'
//include { QUALIMAP_RNASEQ } from '../modules/nf-core/qualimap/rnaseq/main'
//include { DUPRADAR } from '../modules/nf-core/dupradar/main'
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow RNASEQPIPELINE {
    // Receive a channel from main.nf
    take:
    ch_samplesheet // comes from pipeline init and params.input
    
    main:
    // Collects software version outputs from the tools 
    //ch_versions = Channel.empty()
    // Collects output files from each module that MultiQC can parse
    ch_multiqc_files = Channel.empty() 

    // Reusable  channels for reference sources
    ch_star_index = Channel.value([ [ id: 'star_index' ], file(params.star_index, checkIfExists: true) ])
    ch_gtf_tuple  = Channel.value([ [ id: 'gtf' ], file(params.gtf, checkIfExists: true) ])
    ch_salmon_index      = Channel.value(file(params.salmon_index, checkIfExists: true))
    ch_transcriptome_fa  = Channel.value(file(params.transcriptome, checkIfExists: true))
    ch_gtf_file          = Channel.value(file(params.gtf, checkIfExists: true)) // SALMON_QUANT expects a plain file path and not a tuple

    ch_empty_list = Channel.value([])
    /*
     * 1. Run FastQC on the raw reads
     */
    FASTQC_RAW(ch_samplesheet)
    ch_multiqc_files = ch_multiqc_files.mix(FASTQC_RAW.out.zip.collect { it[1] })

    /*
     * 2. Trim adapters with TrimGalore
     */
    TRIMGALORE(ch_samplesheet)
    ch_multiqc_files = ch_multiqc_files.mix(TRIMGALORE.out.log.collect { it[1] })
    ch_multiqc_files = ch_multiqc_files.mix(TRIMGALORE.out.zip.collect { it[1] })

    /*
     * 3. Run FastQC on trimmed reads
     */
    FASTQC_TRIMMED(TRIMGALORE.out.reads)
    ch_multiqc_files = ch_multiqc_files.mix(FASTQC_TRIMMED.out.zip.collect { it[1] })

    /*
     * 4. STAR alignment
     */
    STAR_ALIGN(
        TRIMGALORE.out.reads,
        ch_star_index,
        ch_gtf_tuple,
        false
    )
      // Collect relevant files for MultiQC 
    ch_multiqc_files = ch_multiqc_files.mix(STAR_ALIGN.out.log_final.map { it[1] })

    /*
     * 5. Salmon quantification using STAR transcriptome BAM
     */
    SALMON_QUANT(
        TRIMGALORE.out.reads,
        ch_salmon_index,
        ch_gtf_file,
        ch_transcriptome_fa,
        false, 
        false
    )
    ch_multiqc_files = ch_multiqc_files.mix(SALMON_QUANT.out.results.map { it[1] })

    /*
     * 6. Qualimap RNA-seq on sorted genomic BAM
     */
    // Inputs according to the module interface, sorted aligned is preferred for post-alignment QC modules
    // QUALIMAP_RNASEQ(
    //     STAR_ALIGN.out.bam_sorted_aligned,
    //     ch_gtf_tuple
    // )
    // Collect version info
    //ch_versions      = ch_versions.mix(QUALIMAP_RNASEQ.out.versions_qualimap)
    // Collect files for MultiQC
    //ch_multiqc_files = ch_multiqc_files.mix(QUALIMAP_RNASEQ.out.results)

    /*
     * 7. dupRadar on sorted genomic BAM
     */
    // Inputs according to the module interface, sorted aligned is preferred for post-alignment QC modules
    // DUPRADAR(
    //     STAR_ALIGN.out.bam_sorted_aligned,
    //     ch_gtf_tuple
    // )
    // // Collect version info
    // ch_multiqc_files = ch_multiqc_files.mix(DUPRADAR.out.multiqc)
    // // Collect files for MultiQC
    // ch_multiqc_files = ch_multiqc_files.mix(DUPRADAR.out.versions)

    /*
    * 8. MultiQC
    */
    MULTIQC(
        ch_multiqc_files.collect().ifEmpty([]),
        ch_empty_list,
        ch_empty_list,
        ch_empty_list,
        ch_empty_list,
        ch_empty_list
    )

    emit:
    multiqc_report = MULTIQC.out.report
    multiqc_data = MULTIQC.out.data 

}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
