# Tree projection privacy

`FamilyGraph.build` (also used by the backwards-compatible unnamed constructor)
is the read boundary for charts, profile providers and GEDCOM. It does not retain
unredacted backing rows. Repository/DAO write and maintenance APIs remain trusted
local APIs; a visibility scope is not authentication or authorization. Phase 2
sharing must select the scope from a trusted authorization decision, never from
user-supplied role claims. Database backup/restore is not a sharing export and
remains a full local backup.

## Lifespan

`assessLifespan` returns a `LifespanAssessment` with `reason`, `isLiving`
and `hasRecordedDeathEvidence`. The boolean `inferIsLiving` API remains compatible
and delegates to this assessment. Evidence takes precedence over the age heuristic:

* `explicitDeath`: stored `isLiving == false`, a death date, nonempty death
  qualifier, or death place.
* `deathEvent`: recorded `DEAT` / death event, even without a date.
* `burialOrCremationEvent`: recorded `BURI` / burial or `CREM` / cremation event.
* `ageThreshold`: birth year more than 110 calendar years before the reference
  year, without recorded death evidence. Exactly 110 remains potentially living.
  Birth qualifiers containing a year work when a parsed birth date is absent.
* `potentiallyLiving`: recent birth or unknown dates, conservatively living.

Only the first three reasons have recorded death evidence. Graph rows retain
assessment provenance separately from their normalized `isLiving` value, including
across re-scoping. An age-only ancestor is visible without living-person redaction,
but is **not** asserted deceased in GEDCOM: no `DEAT Y` or `DEAT` subrecord is
fabricated. Recorded death evidence emits a death subrecord when dates, qualifiers
or places exist, otherwise exactly one `DEAT Y`. Owner row-to-companion conversion
and form saves do not persist the age heuristic as an explicit deceased flag.

No schema changes are necessary. This checkout declares schema **15**; that
existing version is deliberately unchanged (the task description mentioned 16).

## Policy matrix

| Scope | Nonprivate deceased | Nonprivate living | Private/restricted |
| --- | --- | --- | --- |
| owner / collaborator | Full | Full | Full |
| sharedViewer | Full | Redacted, structural links retained | Omitted |
| publicLink | Full | Omitted | Omitted |
| gedcomExportRedacted | Full | Redacted / anonymous GEDCOM NAME | Omitted |
| gedcomExportIncludeLiving | Full | Full | Omitted |
| gedcomExportFull | Full | Full | Full |

Any `privacyLevel > 0` is restricted (fail closed). Living shared projections
allow only basic names, gender and structural IDs; dates, places, coordinates,
notes, medical data, occupation, biography, profile photo and stable external
UUID are absent/empty. `graph.node(id).isRedacted` explicitly marks projections.
No public-media classification exists, so related media/facts/notes providers
return no records for omitted or redacted people.

Family partner IDs and child links are pruned before building adjacency indexes.
Families without a visible partner disappear. Family metadata is cleared when
an omitted/redacted member could leak through marriage details, surname changes
or free text; private family notes are never exposed in untrusted scopes.
Applying `forScope` cannot restore information previously removed.

## Providers and exports

`treeVisibilityScopeProvider` defaults to `owner`; existing calls remain valid.
Charts use `familyGraphProvider(treeId)`, including their root person. Profile
lists and relationship items resolve through the same graph. The provider
invalidates on person, family, child-link and event updates.

`GedcomExporter` defaults to `GedcomPrivacyMode.redactLiving`. Use constructor
or method options for `includeLiving` (still excludes private records) or
`includeAllWithPrivate`. Redacted INDI records contain `1 NAME Living //` and
FAMC/FAMS links only. No dates, places, SEX, UUID, notes or alternate names are
emitted. FAM structural links use only surviving cross-references. Unknown-date
records with recorded death evidence export `DEAT Y` so that evidence survives a
round trip; age-threshold inference alone never does.

`hideYearsForLiving` remains cosmetic and cannot unredact a graph. It now also
suppresses age text, which otherwise reveals the hidden birth year.

## Read-only write boundary

`FamilyGraph.node` and `personProjectionProvider` expose `PersonProjection`, an
immutable read view which is neither `PersonSaveData` nor a Drift companion.
It carries `scope`, `isRedacted`, and `lifespan`; `canEdit` requires an unredacted
owner or collaborator projection. Profile edit/delete and relationship mutation
actions are hidden otherwise, and direct non-editor form routes are read-only.

Save inputs remain typed domain inputs/partial Drift companions, never projections.
The form uses `PersonSaveService.updatePerson` with a required source projection;
the repository validates any supplied source and matching person ID before writing.
`ReadOnlyProjectionException` rejects redacted and non-editor sources. Legacy graph
row consumers retain a guarded `ProjectedPersonRecord`: `copyWith` and
`copyWithCompanion` preserve provenance, and `toCompanion` / `toColumns` reject
read-only rows. Re-scoping cannot restore redacted data or grant editor privileges.

Repository and save-service providers inherit `treeVisibilityScopeProvider`;
non-editor instances reject person creates, updates and deletes even if a caller
manually reconstructs a companion without source metadata. Trusted local code can
still construct an owner repository (the backwards-compatible default), and raw
DAOs remain internal trusted persistence APIs. These guards prevent accidental
projection overwrites, **not** hostile code, authentication, or server authorization.
No local guard can recover provenance deliberately discarded into manually rebuilt
values used with an explicitly trusted owner repository.

## Hardened GEDCOM import (schema 15)

The import notifier passes the current trusted visibility scope; only owner and
collaborator imports may write. Import never saves graph projections. `RESN`
restrictions fail closed (`privacyLevel > 0`), and integrity results read through
the scoped graph rather than exposing raw dates/names to a shared viewer.

The pipeline decodes UTF-8/BOM, UTF-16 LE/BE (BOM or detectable zero-byte pattern),
declared ANSEL prefix diacritics and spacing characters, and declared ASCII.
Malformed UTF-8 uses replacement characters instead of throwing; undefined ANSEL
bytes use U+FFFD. Legacy ANSI/IBMPC remain best-effort Latin-1 fallbacks.
`CONT` adds a newline and `CONC` concatenates without trimming significant value
spaces, even after nested subrecords. GEDCOM 7 structures with familiar tags are
tolerated, including source/note pointers; this is not a complete GEDCOM 7 adapter
(calendar escapes, all extension tags and media payloads are not interpreted).

Each batch has a UUID namespace. UUIDv5 maps `(tree, batch, record kind, xref)`
deterministically; supplying `batchId` makes that mapping reproducible. A fresh
default batch retains overlapping imports as new records for duplicate review.
Replaying the same batch ID fails atomically rather than overwriting existing
records. Duplicate xrefs use the first definition with a warning; dangling and
circular pointers are reported. Invalid date expressions are retained verbatim
and reported, never coerced into fabricated dates.

`HUSB`/`WIFE` map through `canonicalPartnerSlots`; single-parent display slots use
recorded gender. Multiple unions reuse the same person rows. Schema 15 permits
only one row per partner pair, so repeated FAM records for that pair coalesce,
with extra metadata retained in person-scoped research notes and a warning.
`PEDI` under INDI/FAMC (or tolerant CHIL/PEDI) maps birth to `biological`, adopted,
foster, step, or unknown. Missing reciprocal CHIL entries can be recovered from
FAMC. Undated `DEAT` is explicit evidence; `BURI`/`CREM` are retained as events so
`LifespanAssessment` preserves burial/cremation provenance without dates.

Full date expressions and precision are retained in existing qualifier fields,
including `BET ... AND ...`; export preserves these expressions. SQLite date
columns retain the app's existing local-midnight convention. Chronology uses
UTC calendar intervals (not timezone instants): year/month precision is expanded,
BEF/AFT have open bounds, and ABT/EST/CAL use a documented +/-2-year policy window.
Only provable interval contradictions warn. Biological parent checks cover birth
ordering, parent age below 12, maternal post-death births and paternal births more
than nine calendar months after death. Death-before-birth and marriage-before-
partner-birth also warn. Non-biological parentage is exempt from biological age
checks. Warnings never reject otherwise valid parentage.

The shared duplicate scorer uses normalized names, common Latin transliteration,
birth/death year proximity and shared parent/partner names. Imported candidates
create canonical `duplicate_markers`, never automatic merges or overwrites.
An iterative reachability guard quarantines cyclic family-child links; Kahn's
topological check validates accepted ancestry and the repository transaction
rechecks each parent edge. A family-child row implies all parents, so the whole
row is quarantined if any implied edge cycles. Candidate ancestor/descendant
merges are reported unsafe and remain review markers; the merge transaction
independently refuses such merges in either direction.

Schema 15 has no dedicated source/identifier table. `_UID` populates `uuid`, and
`_UID`, `REFN`, `AFN`, referenced source text/citation details and notes are also
retained in person-scoped `research_notes` with GEDCOM provenance. Source counts
count persisted person-scoped citations (not distinct global source definitions);
note counts include identifier/xref provenance notes. Unreferenced global source
records are not imported into a tree-level table because research notes have no
tree foreign key. This avoids creating unscoped cross-tree data.

All person, family, child-link, event, research-note and marker inserts run in one
Drift transaction. Unexpected persistence failures roll back the entire batch;
known cyclic links are deliberately skipped and reported. `GedcomImportReport`
(compatible with the previous `GedcomImportResult` name) returns actual counts,
xref mappings, parser/reference warnings, quarantined links, unsafe merge pairs
and chronology warnings. The import details dialog exposes those warnings.
