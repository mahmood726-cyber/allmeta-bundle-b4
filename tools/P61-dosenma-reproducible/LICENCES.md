# Data licences (read on 2026-11-03)

| data set | licence evidence | use here |
|---|---|---|
| osteopain (MBNMAdose 0.5.1) | Package licence GPL-3 (CRAN page https://cran.r-project.org/package=MBNMAdose). Source article: Pedder H et al. Res Synth Methods 2019;10(2):267-286, doi 10.1002/jrsm.1351, read at https://pmc.ncbi.nlm.nih.gov/articles/PMC6563489/ : "open access article" under Creative Commons Attribution 4.0; the article states its data set is in the Supporting Information (OsteoarthritisData.csv). | worked example |
| alog_pcfb, gout, psoriasis75, ssri, triptans (MBNMAdose 0.5.1) | Package licence GPL-3 only. Europe PMC lists the alog_pcfb source (Langford 2016) as not open access; psoriasis75 source (Warren 2019) as cc by-nc-nd; the others were not confirmed. | test corpus only; no clinical reading is reported |

Not verified: that the package's `osteopain` table equals the 2-week subset of OsteoarthritisData.csv (the CSV was not
downloaded in this lane; only CRAN packages and the organisation's repositories may be downloaded), and the help page
gives its source as "Pfizer Ltd.". The worked example therefore rests on the package's GPL-3 licence plus the CC BY 4.0
licence of the article that describes the data.
