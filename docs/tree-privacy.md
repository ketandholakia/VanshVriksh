# Tree projection privacy

`FamilyGraph.build` (also used by the backwards-compatible unnamed constructor)
is the read boundary for charts, profile providers and GEDCOM. It does not retain
unredacted backing rows. Repository/DAO write and maintenance APIs remain trusted
local APIs; a visibility scope is not authentication or authorization. Phase 2
sharing must select the scope from a trusted authorization decision, never from
user-supplied role claims. Database backup/restore is not a sharing export and
remains a full local backup.

## Lifespan

`inferIsLiving` delegates to one scalar rule shared with legacy date formatters:

* Stored `isLiving == false` means explicitly deceased in the current schema.
* Any death date, nonempty death qualifier or death place implies deceased.
* Graph loading folds death, burial and cremation events (including undated
  facts) into that flag before calling inference. GEDCOM import preserves
  undated DEAT/BURI evidence as well.
* A birth year more than 110 calendar years before the reference year implies
  deceased; exactly 110 does not. Qualifier strings containing a year are
  supported when a parsed date is absent.
* No evidence means potentially living. Tests can supply `now` for determinism.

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
deceased records export `DEAT Y` so explicit status survives a round trip.

`hideYearsForLiving` remains cosmetic and cannot unredact a graph. It now also
suppresses age text, which otherwise reveals the hidden birth year.