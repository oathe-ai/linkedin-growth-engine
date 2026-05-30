# Mark Cuban LinkedIn posts — SEED FIXTURE ONLY

30 posts harvested via Internet Archive (Wayback Machine) for development/testing of the
linkedin-growth plugin's voice-extractor flow. NOT representative of an actual user's voice; do NOT use
as a real voice profile for posting.

Source: Internet Archive snapshots of public LinkedIn posts by Mark Cuban (linkedin.com/in/mark-cuban-06a0755b).
Method: Wayback Machine CDX API → archived HTML snapshots → text extraction. The plugin runtime NEVER
performs this kind of scrape; this was a one-time dev-time harvest performed by Claude (not by the plugin).

Files: 30 numbered .txt files, one post per file. Each contains the visible post body text
(typically 80–500 chars). Truly short reactions ("yes", "facts", "busted") were filtered out.
