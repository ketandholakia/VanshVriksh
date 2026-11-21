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
