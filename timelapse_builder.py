#!/usr/bin/env python3
"""
CHRONOFACE Auto-Generated Crash-Safe Timelapse Builder
Generated: 2026-12-24T13:45:47.401Z
Photos Recorded: 12 | Pairwise Votes: 66

Usage:
  pip install pillow
  (Also ensure 'ffmpeg' is installed on your PATH)
  python timelapse_builder.py --root "YOUR_PHOTO_FOLDER" --out timelapse_hd.mp4

Optional flags:
  --width 1080 --height 1080 --sec 0.25 --fps 30 --fade 0 --overlay year --recompute
"""

import argparse
import json
import math
import os
import subprocess
import sys
from pathlib import Path

DATA_JSON = """{
  "generator": "CHRONOFACE v2",
  "exportedAt": "2026-12-24T13:45:47.401Z",
  "settings": {
    "birthYear": null,
    "refYear": 2026,
    "rootHint": "",
    "cacheThumbs": true,
    "readExifHint": false,
    "autoDlMilestone": false,
    "aspect": "1:1",
    "showGuide": true
  },
  "inferredBirthYear": null,
  "diagnostics": {
    "totalSorted": 12,
    "inferredBirthYear": null,
    "birthSource": "Unavailable (sorting by relative stage & calendar cues)",
    "teleAdjustedCount": 0,
    "pairwiseTotal": 66,
    "pairsSatisfied": 51,
    "swapsAccepted": 0,
    "visualJumpBefore": 9.14,
    "visualJumpAfter": 9.14
  },
  "pairwise": [
    {
      "aId": "IMG_0001",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119897330
    },
    {
      "aId": "IMG_0002",
      "bId": "IMG_0010",
      "earlierId": "IMG_0010",
      "ts": 1798119897997
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0006",
      "earlierId": "IMG_0006",
      "ts": 1798119898331
    },
    {
      "aId": "IMG_0009",
      "bId": "IMG_0004",
      "earlierId": "IMG_0004",
      "ts": 1798119898707
    },
    {
      "aId": "IMG_0010",
      "bId": "IMG_0006",
      "earlierId": "IMG_0006",
      "ts": 1798119899126
    },
    {
      "aId": "IMG_0007",
      "bId": "IMG_0005",
      "earlierId": "IMG_0005",
      "ts": 1798119899595
    },
    {
      "aId": "IMG_0003",
      "bId": "IMG_0004",
      "earlierId": "IMG_0004",
      "ts": 1798119900029
    },
    {
      "aId": "IMG_0012",
      "bId": "IMG_0008",
      "earlierId": "IMG_0008",
      "ts": 1798119900462
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0006",
      "earlierId": "IMG_0006",
      "ts": 1798119900881
    },
    {
      "aId": "IMG_0005",
      "bId": "IMG_0008",
      "earlierId": "IMG_0008",
      "ts": 1798119901307
    },
    {
      "aId": "IMG_0012",
      "bId": "IMG_0011",
      "earlierId": "IMG_0011",
      "ts": 1798119901712
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0010",
      "earlierId": "IMG_0010",
      "ts": 1798119902148
    },
    {
      "aId": "IMG_0002",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119902644
    },
    {
      "aId": "IMG_0001",
      "bId": "IMG_0007",
      "earlierId": "IMG_0007",
      "ts": 1798119903049
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119903425
    },
    {
      "aId": "IMG_0005",
      "bId": "IMG_0010",
      "earlierId": "IMG_0010",
      "ts": 1798119903794
    },
    {
      "aId": "IMG_0009",
      "bId": "IMG_0005",
      "earlierId": "IMG_0005",
      "ts": 1798119904168
    },
    {
      "aId": "IMG_0002",
      "bId": "IMG_0001",
      "earlierId": "IMG_0001",
      "ts": 1798119904528
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0010",
      "earlierId": "IMG_0010",
      "ts": 1798119904874
    },
    {
      "aId": "IMG_0009",
      "bId": "IMG_0011",
      "earlierId": "IMG_0011",
      "ts": 1798119905205
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0007",
      "earlierId": "IMG_0007",
      "ts": 1798119905500
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0010",
      "earlierId": "IMG_0010",
      "ts": 1798119905737
    },
    {
      "aId": "IMG_0007",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119905946
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0008",
      "earlierId": "IMG_0008",
      "ts": 1798119906146
    },
    {
      "aId": "IMG_0012",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119906333
    },
    {
      "aId": "IMG_0002",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119906562
    },
    {
      "aId": "IMG_0001",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119906755
    },
    {
      "aId": "IMG_0001",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119906941
    },
    {
      "aId": "IMG_0005",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119907149
    },
    {
      "aId": "IMG_0007",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119907379
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0005",
      "earlierId": "IMG_0005",
      "ts": 1798119907572
    },
    {
      "aId": "IMG_0007",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119907779
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0005",
      "earlierId": "IMG_0005",
      "ts": 1798119908192
    },
    {
      "aId": "IMG_0003",
      "bId": "IMG_0008",
      "earlierId": "IMG_0008",
      "ts": 1798119908430
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0011",
      "earlierId": "IMG_0011",
      "ts": 1798119908647
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119908849
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0007",
      "earlierId": "IMG_0007",
      "ts": 1798119909066
    },
    {
      "aId": "IMG_0003",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119909297
    },
    {
      "aId": "IMG_0003",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119909622
    },
    {
      "aId": "IMG_0012",
      "bId": "IMG_0005",
      "earlierId": "IMG_0005",
      "ts": 1798119909846
    },
    {
      "aId": "IMG_0001",
      "bId": "IMG_0004",
      "earlierId": "IMG_0004",
      "ts": 1798119910070
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119910410
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0011",
      "earlierId": "IMG_0011",
      "ts": 1798119910699
    },
    {
      "aId": "IMG_0010",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119910922
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0007",
      "earlierId": "IMG_0007",
      "ts": 1798119911154
    },
    {
      "aId": "IMG_0010",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119911400
    },
    {
      "aId": "IMG_0010",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119911877
    },
    {
      "aId": "IMG_0006",
      "bId": "IMG_0009",
      "earlierId": "IMG_0009",
      "ts": 1798119912122
    },
    {
      "aId": "IMG_0006",
      "bId": "IMG_0005",
      "earlierId": "IMG_0005",
      "ts": 1798119912376
    },
    {
      "aId": "IMG_0006",
      "bId": "IMG_0012",
      "earlierId": "IMG_0012",
      "ts": 1798119912636
    },
    {
      "aId": "IMG_0006",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119912932
    },
    {
      "aId": "IMG_0007",
      "bId": "IMG_0006",
      "earlierId": "IMG_0006",
      "ts": 1798119913208
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0006",
      "earlierId": "IMG_0006",
      "ts": 1798119913445
    },
    {
      "aId": "IMG_0010",
      "bId": "IMG_0007",
      "earlierId": "IMG_0007",
      "ts": 1798119913691
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0001",
      "earlierId": "IMG_0001",
      "ts": 1798119913937
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0001",
      "earlierId": "IMG_0001",
      "ts": 1798119914269
    },
    {
      "aId": "IMG_0010",
      "bId": "IMG_0001",
      "earlierId": "IMG_0001",
      "ts": 1798119914537
    },
    {
      "aId": "IMG_0006",
      "bId": "IMG_0001",
      "earlierId": "IMG_0001",
      "ts": 1798119914840
    },
    {
      "aId": "IMG_0004",
      "bId": "IMG_0002",
      "earlierId": "IMG_0002",
      "ts": 1798119915123
    },
    {
      "aId": "IMG_0008",
      "bId": "IMG_0002",
      "earlierId": "IMG_0002",
      "ts": 1798119915463
    },
    {
      "aId": "IMG_0011",
      "bId": "IMG_0002",
      "earlierId": "IMG_0002",
      "ts": 1798119915867
    },
    {
      "aId": "IMG_0006",
      "bId": "IMG_0002",
      "earlierId": "IMG_0002",
      "ts": 1798119916423
    },
    {
      "aId": "IMG_0007",
      "bId": "IMG_0002",
      "earlierId": "IMG_0002",
      "ts": 1798119916777
    },
    {
      "aId": "IMG_0002",
      "bId": "IMG_0003",
      "earlierId": "IMG_0003",
      "ts": 1798119917037
    },
    {
      "aId": "IMG_0005",
      "bId": "IMG_0001",
      "earlierId": "IMG_0001",
      "ts": 1798119917333
    },
    {
      "aId": "IMG_0005",
      "bId": "IMG_0002",
      "earlierId": "IMG_0005",
      "ts": 1798119919140
    }
  ],
  "sortedIds": [
    "IMG_0009",
    "IMG_0003",
    "IMG_0005",
    "IMG_0012",
    "IMG_0001",
    "IMG_0002",
    "IMG_0006",
    "IMG_0007",
    "IMG_0010",
    "IMG_0008",
    "IMG_0011",
    "IMG_0004"
  ],
  "photos": [
    {
      "id": "IMG_0001",
      "idx": 0,
      "filename": "demo_random_05_2.jpg",
      "relPath": "demo_samples/demo_random_05_2.jpg",
      "size": 7028,
      "lastModified": 1798119864077,
      "fastSig": "646d4a913a9494b5",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 192.6,
      "lumaStd": 50.7,
      "computed": {
        "tMean": 1922.0879669272417,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 5
      }
    },
    {
      "id": "IMG_0002",
      "idx": 1,
      "filename": "demo_random_10_1.jpg",
      "relPath": "demo_samples/demo_random_10_1.jpg",
      "size": 6995,
      "lastModified": 1798119864071,
      "fastSig": "b19ffefcc557e150",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 195.5,
      "lumaStd": 50.6,
      "computed": {
        "tMean": 1922.2127108378488,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 6
      }
    },
    {
      "id": "IMG_0003",
      "idx": 2,
      "filename": "demo_random_00_3.jpg",
      "relPath": "demo_samples/demo_random_00_3.jpg",
      "size": 7173,
      "lastModified": 1798119864081,
      "fastSig": "e708f4ddf42f6fe1",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 184.2,
      "lumaStd": 49.8,
      "computed": {
        "tMean": 1921.9598033139932,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 2
      }
    },
    {
      "id": "IMG_0004",
      "idx": 3,
      "filename": "demo_random_02_5.jpg",
      "relPath": "demo_samples/demo_random_02_5.jpg",
      "size": 7792,
      "lastModified": 1798119864103,
      "fastSig": "e081f711eb4657d5",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 176.5,
      "lumaStd": 50.5,
      "computed": {
        "tMean": 1922.4800528179214,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 12
      }
    },
    {
      "id": "IMG_0005",
      "idx": 4,
      "filename": "demo_random_08_11.jpg",
      "relPath": "demo_samples/demo_random_08_11.jpg",
      "size": 8296,
      "lastModified": 1798119864139,
      "fastSig": "18a59dbeefff227a",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 150.5,
      "lumaStd": 36.7,
      "computed": {
        "tMean": 1921.9598033139932,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 3
      }
    },
    {
      "id": "IMG_0006",
      "idx": 5,
      "filename": "demo_random_06_9.jpg",
      "relPath": "demo_samples/demo_random_06_9.jpg",
      "size": 7869,
      "lastModified": 1798119864128,
      "fastSig": "a6cbeea6a5a026f2",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 154.7,
      "lumaStd": 34.9,
      "computed": {
        "tMean": 1922.2127108378488,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 7
      }
    },
    {
      "id": "IMG_0007",
      "idx": 6,
      "filename": "demo_random_01_10.jpg",
      "relPath": "demo_samples/demo_random_01_10.jpg",
      "size": 8321,
      "lastModified": 1798119864133,
      "fastSig": "49525d04a15e5770",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 151.8,
      "lumaStd": 38.7,
      "computed": {
        "tMean": 1922.2127108378488,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 8
      }
    },
    {
      "id": "IMG_0008",
      "idx": 7,
      "filename": "demo_random_11_8.jpg",
      "relPath": "demo_samples/demo_random_11_8.jpg",
      "size": 8912,
      "lastModified": 1798119864123,
      "fastSig": "9d5fa12df7b89869",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 146,
      "lumaStd": 49.3,
      "computed": {
        "tMean": 1922.340742874462,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 10
      }
    },
    {
      "id": "IMG_0009",
      "idx": 8,
      "filename": "demo_random_03_0.jpg",
      "relPath": "demo_samples/demo_random_03_0.jpg",
      "size": 6374,
      "lastModified": 1798119864067,
      "fastSig": "c0aaf0e402df2960",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 191.9,
      "lumaStd": 49.3,
      "computed": {
        "tMean": 1921.8202412125372,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 1
      }
    },
    {
      "id": "IMG_0010",
      "idx": 9,
      "filename": "demo_random_07_4.jpg",
      "relPath": "demo_samples/demo_random_07_4.jpg",
      "size": 7431,
      "lastModified": 1798119864088,
      "fastSig": "085caa19825d110d",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 178.2,
      "lumaStd": 50.5,
      "computed": {
        "tMean": 1922.2127108378488,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 9
      }
    },
    {
      "id": "IMG_0011",
      "idx": 10,
      "filename": "demo_random_09_6.jpg",
      "relPath": "demo_samples/demo_random_09_6.jpg",
      "size": 8477,
      "lastModified": 1798119864112,
      "fastSig": "455a7fafe5cf08db",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 169.9,
      "lumaStd": 48.2,
      "computed": {
        "tMean": 1922.340742874462,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 11
      }
    },
    {
      "id": "IMG_0012",
      "idx": 11,
      "filename": "demo_random_04_7.jpg",
      "relPath": "demo_samples/demo_random_04_7.jpg",
      "size": 8794,
      "lastModified": 1798119864117,
      "fastSig": "f909cc725f16eef6",
      "exifDateStr": null,
      "crop": {
        "x": 0.18,
        "y": 0.1,
        "w": 0.64,
        "h": 0.5485714285714286
      },
      "rotation": 0,
      "status": "answered",
      "psych": {
        "stage": 3,
        "year": null,
        "precision": "rough",
        "seasonOrMonth": "unknown",
        "age": null,
        "bioMaturity": 40,
        "isMilestone": false,
        "note": ""
      },
      "lumaMean": 150.2,
      "lumaStd": 50.3,
      "computed": {
        "tMean": 1921.9598033139932,
        "tSigma": 4.4,
        "tDebiased": 1922.15,
        "orderRank": 4
      }
    }
  ]
}"""

DATA = json.loads(DATA_JSON)


def fnv1a32(data: bytes, seed: int) -> int:
    h = seed & 0xFFFFFFFF
    for b in data:
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return h


def compute_fast_sig(path: Path) -> str:
    size = path.stat().st_size
    chunk = 4096
    with path.open("rb") as f:
        head = f.read(min(chunk, size))
        if size > chunk:
            f.seek(max(0, size - chunk))
            tail = f.read(chunk)
        else:
            tail = head
    combined = head + tail + str(size).encode("utf-8")
    h1 = fnv1a32(combined, 0x811C9DC5)
    h2 = fnv1a32(combined, 0x9E3779B9)
    return f"{h1:08x}{h2:08x}"


def index_root_directory(root: Path):
    by_rel = {}
    by_name_size = {}
    all_files = []
    for dirpath, _, filenames in os.walk(root):
        for fn in filenames:
            p = Path(dirpath) / fn
            try:
                st = p.stat()
            except OSError:
                continue
            rel = str(p.relative_to(root)).replace("\\", "/")
            by_rel[rel.lower()] = p
            by_name_size.setdefault((fn.lower(), st.st_size), []).append(p)
            all_files.append((p, st.st_size))
    return by_rel, by_name_size, all_files


def locate_photo(rec, root: Path, by_rel, by_name_size, all_files):
    rel = (rec.get("relPath") or "").replace("\\", "/").lstrip("/")
    if rel:
        direct = root / rel
        if direct.is_file():
            return direct
        if rel.lower() in by_rel:
            return by_rel[rel.lower()]
    fn = (rec.get("filename") or "")
    sz = rec.get("size")
    direct_fn = root / fn
    if direct_fn.is_file():
        return direct_fn
    if sz is not None and (fn.lower(), sz) in by_name_size:
        candidates = by_name_size[(fn.lower(), sz)]
        sig = rec.get("fastSig")
        if sig and len(candidates) > 1:
            for c in candidates:
                if compute_fast_sig(c) == sig:
                    return c
        return candidates[0]
    # Last resort: match exact size + fastSig anywhere in root (even if renamed!)
    sig = rec.get("fastSig")
    if sig and sz is not None:
        for p, fsz in all_files:
            if fsz == sz and compute_fast_sig(p) == sig:
                return p
    return None


def recompute_chronological_order(photos, pairwise, settings):
    """Bayesian + Telescoping + Pairwise MAP order mirror in Python."""
    stage_mids = [1.0, 4.0, 8.5, 14.5, 21.5, 32.0, 49.0, 70.0]
    stage_sigs = [1.0, 1.3, 2.2, 2.2, 3.0, 5.5, 7.5, 12.0]
    prec_sigs = {"exact": 0.12, "close": 1.0, "rough": 2.5, "vague": 5.0}
    prec_tele = {"exact": 0.0, "close": 0.3, "rough": 0.7, "vague": 1.0}
    ref_year = settings.get("refYear") or 2026

    active = [p for p in photos if p.get("status") != "excluded"]
    b_est = settings.get("birthYear")
    if b_est is None:
        pairs = []
        for p in active:
            ps = p.get("psych") or {}
            y, a = ps.get("year"), ps.get("age")
            if y is not None and a is not None:
                sy = prec_sigs.get(ps.get("precision", "rough"), 2.5)
                sa = 1.0 + 0.04 * float(a)
                w = 1.0 / (sy * sy + sa * sa)
                pairs.append((float(y) - float(a), w))
        if pairs:
            pairs.sort(key=lambda x: x[0])
            tot_w = sum(w for _, w in pairs) / 2.0
            acc = 0.0
            for val, w in pairs:
                acc += w
                if acc >= tot_w:
                    b_est = val
                    break

    t_map = {}
    s_map = {}
    for p in active:
        ps = p.get("psych") or {}
        st = int(ps.get("stage", 3))
        prec = ps.get("precision", "rough")
        obs = []
        y = ps.get("year")
        if y is not None:
            elapsed = max(0.0, ref_year - float(y))
            y_deb = float(y) - 0.045 * prec_tele.get(prec, 0.7) * max(0.0, elapsed - 3.0)
            sm = ps.get("seasonOrMonth", "unknown")
            frac = 0.5
            extra_s = 0.35
            if sm.startswith("m"):
                frac = (int(sm[1:]) - 0.5) / 12.0
                extra_s = 0.05
            elif sm == "season_early":
                frac, extra_s = 0.125, 0.15
            elif sm == "season_spring":
                frac, extra_s = 0.375, 0.15
            elif sm == "season_summer":
                frac, extra_s = 0.625, 0.15
            elif sm == "season_late":
                frac, extra_s = 0.875, 0.15
            sig_y = math.sqrt(prec_sigs.get(prec, 2.5) ** 2 + extra_s ** 2)
            obs.append((y_deb + frac, sig_y))

        a = ps.get("age")
        if a is not None and b_est is not None:
            sa = (0.75 + 0.03 * a) if a <= 18 else (1.3 + 0.06 * (a - 18))
            obs.append((b_est + float(a), sa))

        if b_est is not None:
            obs.append((b_est + stage_mids[st], stage_sigs[st] * 1.5))

        if not obs:
            t_map[p["id"]] = float(stage_mids[st])
            s_map[p["id"]] = 5.0
        else:
            wsum = sum(1.0 / (s * s) for _, s in obs)
            mu = sum(m / (s * s) for m, s in obs) / wsum
            t_map[p["id"]] = mu
            s_map[p["id"]] = 1.0 / math.sqrt(wsum)

    # Pairwise MAP refinement
    mu0 = dict(t_map)
    beta = 0.35
    for _ in range(150):
        grad = {pid: -(t_map[pid] - mu0[pid]) / max(0.01, s_map[pid] ** 2) for pid in t_map}
        for c in pairwise:
            e = c["earlierId"]
            l = c["bId"] if c["aId"] == e else c["aId"]
            if e in t_map and l in t_map:
                z = max(-20.0, min(20.0, (t_map[l] - t_map[e]) / beta))
                prob = 1.0 / (1.0 + math.exp(-z))
                g = (1.0 - prob) / beta
                grad[e] -= g
                grad[l] += g
        for pid in t_map:
            t_map[pid] += 0.05 * grad[pid]

    active.sort(key=lambda p: (t_map[p["id"]], (p.get("psych") or {}).get("bioMaturity", 50)))
    return active, t_map


def main():
    parser = argparse.ArgumentParser(description="Render full-res timelapse from CHRONOFACE backup.")
    parser.add_argument("--root", default=DATA["settings"].get("rootHint") or ".", help="Root folder containing your photos")
    parser.add_argument("--out", default="chronological_timelapse.mp4", help="Output MP4 path")
    parser.add_argument("--width", type=int, default=1080)
    parser.add_argument("--height", type=int, default=1080)
    parser.add_argument("--sec", type=float, default=0.30, help="Seconds per photo")
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--fade", type=int, default=0, help="Crossfade frames between photos")
    parser.add_argument("--balance-luma", action="store_true", help="Normalize exposure across faces")
    parser.add_argument("--overlay", choices=["none", "year", "year_age"], default="none")
    parser.add_argument("--recompute", action="store_true", help="Re-run chronological sorter in Python")
    args = parser.parse_args()

    try:
        from PIL import Image, ImageOps, ImageEnhance, ImageDraw
    except ImportError:
        print("ERROR: Pillow is required. Install with: pip install pillow", file=sys.stderr)
        sys.exit(1)

    root = Path(args.root).expanduser().resolve()
    if not root.exists():
        print(f"ERROR: Root directory not found: {root}", file=sys.stderr)
        sys.exit(1)

    print(f"Indexing photos inside: {root} ...")
    by_rel, by_name_size, all_files = index_root_directory(root)

    photos_by_id = {p["id"]: p for p in DATA["photos"]}
    if args.recompute or not DATA.get("sortedIds"):
        ordered, t_map = recompute_chronological_order(DATA["photos"], DATA.get("pairwise", []), DATA["settings"])
    else:
        ordered = [photos_by_id[pid] for pid in DATA["sortedIds"] if pid in photos_by_id and photos_by_id[pid].get("status") != "excluded"]
        t_map = {p["id"]: (p.get("computed") or {}).get("tMean") for p in ordered}

    if not ordered:
        print("ERROR: No included photos found in dataset.", file=sys.stderr)
        sys.exit(1)

    cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo",
        "-vcodec", "rawvideo",
        "-pix_fmt", "rgb24",
        "-s", f"{args.width}x{args.height}",
        "-r", str(args.fps),
        "-i", "-",
        "-c:v", "libx264",
        "-pix_fmt", "yuv420p",
        "-crf", "18",
        "-preset", "medium",
        "-movflags", "+faststart",
        args.out
    ]
    print("Launching FFmpeg:", " ".join(cmd))
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)

    hold_frames = max(1, round(args.sec * args.fps))
    prev_img = None
    missing = 0
    rendered = 0

    for idx, rec in enumerate(ordered):
        fpath = locate_photo(rec, root, by_rel, by_name_size, all_files)
        if fpath is None:
            print(f"[MISSING] {rec['id']} ({rec.get('filename')})")
            missing += 1
            continue

        with Image.open(fpath) as im:
            im = ImageOps.exif_transpose(im).convert("RGB")
            rot = int(rec.get("rotation") or 0)
            if rot:
                im = im.rotate(-rot, expand=True)
            iw, ih = im.size
            c = rec.get("crop") or {"x": 0.15, "y": 0.1, "w": 0.7, "h": 0.7}
            x0 = max(0, min(iw - 1, int(round(c["x"] * iw))))
            y0 = max(0, min(ih - 1, int(round(c["y"] * ih))))
            x1 = max(x0 + 1, min(iw, int(round((c["x"] + c["w"]) * iw))))
            y1 = max(y0 + 1, min(ih, int(round((c["y"] + c["h"]) * ih))))
            cropped = im.crop((x0, y0, x1, y1)).resize((args.width, args.height), Image.Resampling.LANCZOS)

            if args.balance_luma and rec.get("lumaMean"):
                lm = float(rec["lumaMean"])
                if lm > 10:
                    factor = max(0.65, min(1.45, 132.0 / lm))
                    cropped = ImageEnhance.Brightness(cropped).enhance(factor)

            if args.overlay != "none":
                draw = ImageDraw.Draw(cropped)
                t_val = t_map.get(rec["id"])
                txt = f"~{int(round(t_val))}" if t_val else rec["id"]
                if args.overlay == "year_age":
                    age_v = (rec.get("psych") or {}).get("age")
                    if age_v is not None:
                        txt += f" (Age ~{age_v})"
                draw.rectangle([10, args.height - 40, 220, args.height - 10], fill=(0, 0, 0))
                draw.text((18, args.height - 32), txt, fill=(255, 255, 255))

        if prev_img is not None and args.fade > 0:
            for s in range(1, args.fade + 1):
                alpha = s / (args.fade + 1)
                blended = Image.blend(prev_img, cropped, alpha)
                proc.stdin.write(blended.tobytes())

        raw_bytes = cropped.tobytes()
        for _ in range(hold_frames):
            proc.stdin.write(raw_bytes)

        prev_img = cropped
        rendered += 1
        print(f"Processed {idx + 1}/{len(ordered)}: {rec['id']} -> {fpath.name}")

    proc.stdin.close()
    rc = proc.wait()
    print(f"Done! Rendered={rendered}, Missing={missing}, FFmpeg exit={rc}, Output={args.out}")


if __name__ == "__main__":
    main()
