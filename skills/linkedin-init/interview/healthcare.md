# Healthcare-audience follow-ups

Use after primary-audience = "Indian healthcare" or "US healthcare" is selected.

## Suggested topic mix (default — user confirms or edits)

```
ai-in-clinical-workflows: 30
ehr-and-interop:           25
public-health-policy:      20
healthtech-startups:       15
privacy-compliance:        10
```

(Sums to 100. India audience: bias public-health-policy toward Ayushman Bharat / ABDM. US audience: bias toward CMS / ONC interop rules.)

## Discovery seed queries (used by the peer-discovery subagent)

For healthcare audiences, seed the web search with phrases like:
- `"${topic_family}" substack 2026`
- `"${topic_family}" newsletter`
- `digital health writer ${topic_family}`
- `site:substack.com "${topic_family}"` (or beehiiv, hey.com, etc.)
- `site:linkedin.com/in/ "${topic_family}"` (Google search only — never navigate to the result)

Bias India queries with "India" or "Bharat" in the search; bias US queries with "US healthcare" / "CMS" / "ONC".

## Topic taxonomy (offer as multi-select for the topic mix)

- AI in clinical workflows (radiology, pathology, triage)
- EHR adoption + interoperability (FHIR, HL7, ABDM, ONC rules)
- Telemedicine + RPM regulation and reimbursement
- Healthtech startup funding and exits
- Public-health policy (Ayushman Bharat for India; CMS rules for US)
- Hospital ops, revenue cycle, prior auth
- Patient experience + digital front door
- Pharma + medtech adjacency
- Healthcare workforce + clinician burnout
- Privacy, security, HIPAA/DPDP compliance

## Common pitfalls — bake into eval-rules

- Implying clinical advice that requires regulator-approved labeling
- Comparative effectiveness claims without trial citation
- Naming individual clinicians/patients in case studies without explicit consent
- Conflating FDA clearance (510(k)) with FDA approval (PMA)
- Confusing ABDM, Ayushman Bharat PMJAY, and NDHM; they're distinct programs
- US/India regulatory mash-ups without flagging which jurisdiction

## Sign-off patterns that work

- "Working on this. What are you seeing?"
- "What am I missing?"
- "[role] at [org] thinking out loud."

## Banned phrases for this audience (add to slop blocklist)

- "revolutionize healthcare"
- "patients deserve"
- "in today's healthcare landscape"
- "AI will replace doctors" (and its opposite)
