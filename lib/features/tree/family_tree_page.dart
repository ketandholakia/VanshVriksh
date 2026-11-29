import 'dart:math' as math;

import 'package:vanshvriksh/data/models/person_lifespan_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/brand_background.dart';
import '../../core/extensions/genealogy_person_extensions.dart';
import '../../core/widgets/person_avatar.dart';
import '../../data/database/app_database.dart';
import '../people/people_providers.dart';
import '../settings/app_settings_provider.dart';
import '../settings/display_formatters.dart';
import 'chart_canvas.dart';
import 'family_charts_pages.dart';
import 'generation_tree_layout.dart';
import 'tree_chart_page_scaffold.dart';
import 'tree_models.dart';
import 'tree_providers.dart';
import 'tree_view_mode_toggle.dart';

class FamilyTreePage extends ConsumerStatefulWidget {
  const FamilyTreePage({super.key, this.rootPersonId});

  final String? rootPersonId;

  @override
  ConsumerState<FamilyTreePage> createState() => _FamilyTreePageState();
}

class _FamilyTreePageState extends ConsumerState<FamilyTreePage>
    with TreeRootPersonHost<FamilyTreePage> {
  @override
  String? get routeRootPersonId => widget.rootPersonId;

  @override
  Widget build(BuildContext context) {
    final chart = watchTreeChartPageState(
      ref,
      routeRootPersonId: widget.rootPersonId,
    );
    final rootId = chart.rootId;
    final peopleAsync = ref.watch(peopleListProvider);
    final firstPersonAsync = ref.watch(firstPersonProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Family Tree'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TreeFanModeToggle(
              selectedMode: TreeViewMode.tree,
              onTreeSelected: () {},
              onFanSelected: () {
                if (rootId == null) return;
                context.push('/fan-tree/$rootId');
              },
            ),
          ),
          IconButton(
            tooltip: 'Chart types',
            onPressed: rootId == null
                ? null
                : () => showChartPicker(context, rootId),
            icon: const Icon(Icons.grid_view_outlined),
          ),
          IconButton(
            tooltip: 'People',
            onPressed: () => context.push('/people'),
            icon: const Icon(Icons.people_alt_outlined),
          ),
        ],
      ),
      body: firstPersonAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Failed to load tree:\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (firstPerson) => rootId == null
            ? EmptyChartView(
                icon: Icons.account_tree_outlined,
                title: 'No family tree yet',
                message:
                    'Add your first family member to start building the tree.',
                onAddPerson: () => context.push('/people/add?returnTo=/tree'),
              )
            : Column(
                children: [
                  peopleAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (error, stackTrace) => const SizedBox.shrink(),
                    data: (people) => RootPersonSelector(
                      people: people,
                      selectedPersonId: rootId,
                      onChanged: (personId) {
                        if (personId == null) return;
                        ref
                            .read(selectedRootPersonIdProvider.notifier)
                            .setRootPersonId(personId);
                      },
                    ),
                  ),
                  const ChartHintCard(
                    text:
                        'Tap a card to view profile. Long press a person to make them root. Pinch to zoom and drag to move.',
                  ),
                  Expanded(
                    child: ref
                        .watch(multiGenFamilyTreeProvider(rootId))
                        .when(
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (error, stackTrace) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Failed to render tree:\n$error',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          data: (treeData) => treeData == null
                              ? const Center(
                                  child: Text('Selected person not found'),
                                )
                              : _GenerationTreeCanvas(
                                  treeData: treeData,
                                  dateFormat: chart.dateFormat,
                                  labelStyle: chart.labelStyle,
                                  photoFitMode: chart.photoFitMode,
                                  spacing: chart.spacing,
                                  density: chart.density,
                                  lineThickness: chart.lineThickness,
                                  hideYearsForLiving: chart.hideYearsForLiving,
                                  zoomOnLoad: chart.zoomOnLoad,
                                ),
                        ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _GenerationTreeCanvas extends StatefulWidget {
  const _GenerationTreeCanvas({
    required this.treeData,
    required this.dateFormat,
    required this.labelStyle,
    required this.photoFitMode,
    required this.spacing,
    required this.density,
    required this.lineThickness,
    required this.hideYearsForLiving,
    required this.zoomOnLoad,
  });

  final MultiGenFamilyTreeData treeData;
  final DateDisplayFormat dateFormat;
  final RelationshipLabelStyle labelStyle;
  final PersonPhotoFitMode photoFitMode;
  final TreeCardSpacing spacing;
  final TreeCardDensity density;
  final TreeLineThickness lineThickness;
  final bool hideYearsForLiving;
  final bool zoomOnLoad;

  @override
  State<_GenerationTreeCanvas> createState() => _GenerationTreeCanvasState();
}

class _GenerationTreeCanvasState extends State<_GenerationTreeCanvas> {
  final TransformationController _controller = TransformationController();
  bool _fittedToViewport = false;

  @override
  void didUpdateWidget(covariant _GenerationTreeCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.treeData.rootPerson.id != widget.treeData.rootPerson.id) {
      _fittedToViewport = false;
      _controller.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double get _densityFactor => switch (widget.density) {
    TreeCardDensity.compact => 0.9,
    TreeCardDensity.normal => 1.0,
    TreeCardDensity.spacious => 1.12,
  };

  double get _lineThicknessValue => switch (widget.lineThickness) {
    TreeLineThickness.thin => 1.4,
    TreeLineThickness.thick => 3.2,
    TreeLineThickness.normal => 2.2,
  };

  GenerationTreeLayout _layout() {
    final (coupleGap, siblingGap, levelGap) = switch (widget.spacing) {
      TreeCardSpacing.compact => (14.0, 16.0, 34.0),
      TreeCardSpacing.spacious => (36.0, 46.0, 84.0),
      TreeCardSpacing.normal => (26.0, 30.0, 56.0),
    };
    return computeGenerationTreeLayout(
      rootId: widget.treeData.rootPerson.id,
      couples: [
        for (final couple in widget.treeData.couples)
          TreeLayoutCouple(
            familyId: couple.familyId,
            partnerIds: couple.partnerIds,
            childIds: couple.childIds,
          ),
      ],
      cardSize: Size(180 * _densityFactor, 82 * _densityFactor),
      coupleGap: coupleGap,
      siblingGap: siblingGap,
      levelGap: levelGap,
    );
  }

  /// Frame the whole tree on open instead of dropping the user into the
  /// top-left corner where a wide tree looks like a single card.
  void _fitToViewport(Size viewport, Size canvas) {
    if (_fittedToViewport || viewport.isEmpty || canvas.isEmpty) return;
    _fittedToViewport = true;
    final scale = math.min(
      1.0,
      math.min(viewport.width / canvas.width, viewport.height / canvas.height),
    );
    _controller.value = Matrix4.identity()
      ..translateByDouble(
        (viewport.width - canvas.width * scale) / 2,
        (viewport.height - canvas.height * scale) / 2,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout();
    final colorScheme = Theme.of(context).colorScheme;
    final rootId = widget.treeData.rootPerson.id;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        if (widget.zoomOnLoad && !_fittedToViewport && !viewport.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _fitToViewport(viewport, layout.canvasSize);
          });
        }

        return InteractiveViewer(
          constrained: false,
          transformationController: _controller,
          boundaryMargin: const EdgeInsets.all(1200),
          minScale: 0.05,
          maxScale: 2.5,
          child: SizedBox(
            width: layout.canvasSize.width,
            height: layout.canvasSize.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: ChartConnectorPainter(
                      connectors: layout.connectors,
                      color: colorScheme.primary.withValues(alpha: 0.6),
                      strokeWidth: _lineThicknessValue,
                    ),
                  ),
                ),
                for (final entry in layout.cardRects.entries)
                  if (widget.treeData.nodes[entry.key] != null)
                    Positioned(
                      left: entry.value.left,
                      top: entry.value.top,
                      width: entry.value.width,
                      height: entry.value.height,
                      child: _TreePersonCard(
                        person: widget.treeData.nodes[entry.key]!,
                        relationLabel: entry.key == rootId ? 'Root' : '',
                        isRoot: entry.key == rootId,
                        isHint: false,
                        dateFormat: widget.dateFormat,
                        labelStyle: widget.labelStyle,
                        photoFitMode: widget.photoFitMode,
                        density: widget.density,
                        hideYearsForLiving: widget.hideYearsForLiving,
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TreePersonCard extends StatelessWidget {
  const _TreePersonCard({
    required this.person,
    required this.relationLabel,
    required this.isRoot,
    required this.isHint,
    required this.dateFormat,
    required this.labelStyle,
    required this.photoFitMode,
    required this.density,
    required this.hideYearsForLiving,
  });

  final GenealogyPerson person;
  final String relationLabel;
  final bool isRoot;
  final bool isHint;
  final DateDisplayFormat dateFormat;
  final RelationshipLabelStyle labelStyle;
  final PersonPhotoFitMode photoFitMode;
  final TreeCardDensity density;
  final bool hideYearsForLiving;

  double get _densityFactor => switch (density) {
    TreeCardDensity.compact => 0.9,
    TreeCardDensity.normal => 1.0,
    TreeCardDensity.spacious => 1.12,
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;
    if (isHint) {
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openAddPersonChoice(context),
        child: Card(
          color: _hintCardColor(context),
          elevation: 0,
          shadowColor: colorScheme.shadow.withValues(
            alpha: isDark ? 0.22 : 0.12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.all(10 * _densityFactor),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18 * _densityFactor,
                  backgroundColor: colorScheme.primaryContainer,
                  child: _hintAvatar(context),
                ),
                SizedBox(width: 10 * _densityFactor),
                Expanded(
                  child: Text(
                    relationLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13.8 * _densityFactor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final initial = person.fullName.trim().isNotEmpty
        ? person.fullName.trim()[0].toUpperCase()
        : '?';

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('/people/${person.id}'),
      onLongPress: () => context.push('/tree/${person.id}'),
      child: Card(
        color: isRoot ? colorScheme.primaryContainer : colorScheme.surface,
        elevation: isRoot ? 2 : 0,
        shadowColor: isRoot
            ? colorScheme.primary.withValues(alpha: 0.2)
            : colorScheme.shadow.withValues(alpha: isDark ? 0.18 : 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isRoot
                ? colorScheme.primary.withValues(alpha: 0.28)
                : colorScheme.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(11 * _densityFactor),
          child: Stack(
            children: [
              const Positioned.fill(
                child: BrandWatermark(
                  alignment: Alignment.centerRight,
                  opacity: 0.03,
                  scale: 0.95,
                  padding: EdgeInsets.only(right: 2),
                ),
              ),
              Row(
                children: [
                  PersonAvatar(
                    photoPath: person.profilePhotoPath,
                    initialText: initial,
                    size: isRoot ? 56 * _densityFactor : 52 * _densityFactor,
                    fitMode: photoFitMode,
                  ),
                  SizedBox(width: 10 * _densityFactor),
                  Expanded(
                    child: DefaultTextStyle(
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            person.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: isRoot
                                  ? 15.1 * _densityFactor
                                  : 14.5 * _densityFactor,
                            ),
                          ),
                          SizedBox(height: 3 * _densityFactor),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _genderIcon(),
                                size: 13.5 * _densityFactor,
                                color: _genderColor(context),
                              ),
                              SizedBox(width: 4 * _densityFactor),
                              Text(
                                relationLabel,
                                style: TextStyle(
                                  fontSize: 12 * _densityFactor,
                                  fontWeight: FontWeight.w600,
                                  color: _relationLabelColor(context),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 3 * _densityFactor),
                          Text(
                            formatLifespanForDisplay(
                              person.birthDate,
                              person.deathDate,
                              dateFormat,
                              person: person,
                              isLiving: inferIsLiving(person),
                              hideYearsForLiving: hideYearsForLiving,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12 * _densityFactor,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _genderIcon() {
    switch (person.gender) {
      case 'male':
        return Icons.male;
      case 'female':
        return Icons.female;
      default:
        return Icons.person_outline;
    }
  }

  Color _genderColor(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (person.gender) {
      case 'male':
        return colorScheme.primary;
      case 'female':
        return colorScheme.secondary;
      default:
        return colorScheme.onSurfaceVariant;
    }
  }

  Color _relationLabelColor(BuildContext context) {
    if (isRoot) return Theme.of(context).colorScheme.primary;
    if (relationLabel == 'Father' ||
        relationLabel == 'Mother' ||
        relationLabel == 'Parent') {
      return Theme.of(context).colorScheme.tertiary;
    }
    if (relationLabel == 'Husband' ||
        relationLabel == 'Wife' ||
        relationLabel == 'Spouse') {
      return Theme.of(context).colorScheme.secondary;
    }
    if (relationLabel == 'Son' ||
        relationLabel == 'Daughter' ||
        relationLabel == 'Child') {
      return Theme.of(context).colorScheme.primary;
    }
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }

  Color _hintCardColor(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (relationLabel) {
      case 'Add Parent':
        return colorScheme.surfaceContainerHighest;
      case 'Add Spouse':
        return colorScheme.surfaceContainerHighest;
      case 'Add Son or Daughter':
        return colorScheme.surfaceContainerHighest;
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Widget _hintAvatar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    switch (relationLabel) {
      case 'Add Parent':
        if (labelStyle == RelationshipLabelStyle.neutral) {
          return Icon(
            Icons.family_restroom_outlined,
            color: colorScheme.tertiary,
          );
        }
        return SizedBox(
          width: 26,
          height: 26,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Icon(Icons.male, size: 16, color: colorScheme.primary),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Icon(
                  Icons.female,
                  size: 16,
                  color: colorScheme.secondary,
                ),
              ),
            ],
          ),
        );
      case 'Add Son or Daughter':
        return Icon(Icons.child_care_outlined, color: colorScheme.primary);
      case 'Add Spouse':
        if (labelStyle == RelationshipLabelStyle.neutral) {
          return Icon(Icons.favorite_border, color: colorScheme.secondary);
        }
        return Icon(Icons.favorite_border, color: colorScheme.secondary);
      default:
        return Icon(
          Icons.person_add_alt_1_outlined,
          color: colorScheme.primary,
        );
    }
  }

  void _openAddPersonChoice(BuildContext context) {
    final relationKind = _relationKind();
    final relationLabel = _relationLabelForAction();
    final existingLabel = _existingActionLabel();
    final createLabel = _createActionLabel();
    final sheetTheme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Add $relationLabel',
                  style: sheetTheme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Choose whether to connect someone already in the tree or create a new person first.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    context.go(
                      '/people/${person.id}/add-relationship?${Uri(queryParameters: {'relation': relationKind}).query}',
                    );
                  },
                  icon: const Icon(Icons.person_search_outlined),
                  label: Text(existingLabel),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    context.go(
                      '/people/add?${Uri(queryParameters: {'linkPersonId': person.id, 'relationKind': relationKind, 'returnTo': '/tree', 'initialGender': _initialGenderForRelation()}).query}',
                    );
                  },
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: Text(createLabel),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _relationKind() {
    switch (relationLabel) {
      case 'Add Parent':
        return 'parent';
      case 'Add Son or Daughter':
        return 'child';
      case 'Add Spouse':
        return 'spouse';
      default:
        return 'parent';
    }
  }

  String _relationLabelForAction() {
    switch (relationLabel) {
      case 'Add Parent':
        return person.gender == 'female' ? 'mother' : 'father';
      case 'Add Son or Daughter':
        return 'child';
      case 'Add Spouse':
        return 'spouse';
      default:
        return 'relationship';
    }
  }

  String _existingActionLabel() {
    switch (relationLabel) {
      case 'Add Parent':
        return 'Link existing parent';
      case 'Add Son or Daughter':
        return 'Link existing son or daughter';
      case 'Add Spouse':
        return 'Link existing spouse';
      default:
        return 'Link existing person';
    }
  }

  String _createActionLabel() {
    switch (relationLabel) {
      case 'Add Spouse':
        return 'Create Spouse';
      case 'Add Parent':
        return 'Create New Parent';
      case 'Add Son or Daughter':
        return 'Create New Son or Daughter';
      default:
        return 'Create New Person';
    }
  }

  String _initialGenderForRelation() {
    switch (relationLabel) {
      case 'Add Parent':
        return person.gender == 'female' ? 'female' : 'male';
      case 'Add Son or Daughter':
        return 'other';
      case 'Add Spouse':
        return 'other';
      default:
        return 'other';
    }
  }
}
