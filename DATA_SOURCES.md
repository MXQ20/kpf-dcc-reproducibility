# Data sources

This file records the public sources used by the topology, static-OD and measured-OD analyses. It also separates files created by the authors from third-party material.

## Abilene measured traffic

- Dataset: Yin Zhang Abilene traffic matrices
- Sampling interval: five minutes
- Coverage described by SNDlib: March to September 2004, with missing intervals
- Original project page: <http://userweb.cs.utexas.edu/~yzhang/research/AbileneTM/>
- Expected archive: `directed-abilene-zhang-5min-over-6months-ALL-native.tgz`
- Archive size used in the analysis: 49,203,514 bytes
- SHA-256: `2F311130D77E40DB88DA1AA6DB8055B6FCE8D077BF4BAE87398563E1B84E70CE`
- Fixed replay times: `data/anchors/abilene_anchors.csv`

After checksum verification, extract the native demand-matrix text files to:

```text
data/raw/abilene/directed-abilene-zhang-5min-over-6months-ALL-native/
```

## GEANT measured traffic

- Dataset: anonymized GEANT traffic matrices associated with Steve Uhlig and the SNDlib release
- Sampling interval: fifteen minutes
- Coverage described by SNDlib: May to August 2005
- Archive page: <http://totem.run.montefiore.ulg.ac.be/files/data/traffic-matrices-anonymized-v2.tar.bz2>
- Dataset paper: <http://www.info.ucl.ac.be/~suh/papers/traffic-matrices.pdf>
- Expected local archive name: `geant_dynamic.tgz`
- Archive size used in the analysis: 39,570,674 bytes
- SHA-256: `92D72A808D6DE9D26BE66844C098D3F32D5B9BB6C69AF170E82B73118FAEF0DF`
- Fixed replay times: `data/anchors/geant_anchors.csv`

After checksum verification, extract the native demand-matrix text files to:

```text
data/raw/geant/directed-geant-uhlig-15min-over-4months-ALL-native/
```

The source websites are external and may move. If a link is unavailable, use the dataset citation and the checksum above to identify an archived copy. Do not substitute a similarly named file without checking its hash and contents.

## Static OD and network instances

The static-OD analysis used the Abilene and Germany50 instances distributed through SNDlib:

- SNDlib: <https://sndlib.put.poznan.pl/>

The released bundle contains the processed inputs and scenario-level results needed to inspect the paper's static-OD analysis. SNDlib remains the source of record for the original instances.

## Published topology set

The 30-topology transfer used topology records obtained through TopoHub:

- TopoHub repository: <https://github.com/piotrjurkiewicz/topohub>
- Frozen source revision: `db1a31247ffd4ed5875d584c91fed305a3f94a1e`
- Released topology records: `data/inputs/topologies`

TopoHub software is distributed under the MIT License. That software license should not be read as a blanket license for every upstream topology dataset. Cite TopoHub and the original data source as required by the source records.

## Files created for this study

The following are author-created or derived research files:

- matched source fields and fixed synthetic inputs in `data/inputs`
- fixed measured-OD anchor lists in `data/anchors`
- scenario and trajectory outputs in `results`
- analysis and controller code in `code`

The measured replay normalizes each matrix to a common total demand. The released outputs therefore test temporal redistribution of demand, not growth in aggregate traffic volume.

## Redistribution boundary

The original Abilene and GEANT archives are intentionally excluded because a clear permission for redistribution with this repository has not been established. Their filenames, sizes, checksums, processing code, fixed anchors and derived scenario outputs are provided instead.

Any repository license added later should cover only the authors' code and original derived materials. It must not be presented as relicensing third-party traffic or topology data.
