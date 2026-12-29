# Numbers are checked against the source

6 November 2026, repaired 29 December 2026

**Decision.** A sentence from the model that holds a number which is not in the text it was given is thrown away. It is not corrected, and the model is not asked again. If too little is left, no summary is shown.

**Why.** A wrong figure about a company does harm, and it looks exactly like a right one. This is the one kind of mistake that code can find with certainty.

The first check looked for the digits anywhere in the source, so "5 %" passed when the source said "15 %". Now [BriefingVerifier](../../Investor%20news/Radar/BriefingVerifier.swift) compares whole numbers, and [a test](../testing.md) holds on to that very case.

**What it costs.**

- A fair rounding is lost. A source with 5,260 million and a sentence with 5.3 billion do not agree.
- It is a net and not a proof. A right number beside the wrong word gets through, and so does one written in letters.
