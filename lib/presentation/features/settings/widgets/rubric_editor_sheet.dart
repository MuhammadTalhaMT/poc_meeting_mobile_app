import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:burj/domain/entities/scoring_rubric.dart';
import 'package:burj/presentation/shared/app_theme.dart';
import 'package:burj/presentation/shared/widgets/gradient_button.dart';

/// Full-screen modal bottom sheet for creating/editing custom rubrics.
class RubricEditorSheet extends StatefulWidget {
  /// If non-null, we're editing a copy of this rubric.
  final ScoringRubric? baseRubric;

  const RubricEditorSheet({super.key, this.baseRubric});

  /// Show the editor as a full-screen modal and return the created/edited rubric.
  static Future<ScoringRubric?> show(BuildContext context,
      {ScoringRubric? baseRubric}) {
    return showModalBottomSheet<ScoringRubric>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => RubricEditorSheet(baseRubric: baseRubric),
    );
  }

  @override
  State<RubricEditorSheet> createState() => _RubricEditorSheetState();
}

class _RubricEditorSheetState extends State<RubricEditorSheet> {
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  late List<_CriterionEntry> _criteria;

  @override
  void initState() {
    super.initState();
    final base = widget.baseRubric;
    _nameController = TextEditingController(
      text: base != null ? '${base.name} (Custom)' : '',
    );
    _descriptionController = TextEditingController(
      text: base?.description ?? '',
    );
    _criteria = base?.criteria
            .map((c) => _CriterionEntry(
                  nameController: TextEditingController(text: c.name),
                  descriptionController:
                      TextEditingController(text: c.description),
                  weight: c.weight,
                ))
            .toList() ??
        [_CriterionEntry.empty()];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    for (final c in _criteria) {
      c.nameController.dispose();
      c.descriptionController.dispose();
    }
    super.dispose();
  }

  double get _totalWeight =>
      _criteria.fold(0.0, (sum, c) => sum + c.weight);

  bool get _isValid =>
      _nameController.text.trim().isNotEmpty &&
      _criteria.isNotEmpty &&
      _criteria.every((c) => c.nameController.text.trim().isNotEmpty);

  void _addCriterion() {
    setState(() => _criteria.add(_CriterionEntry.empty()));
  }

  void _removeCriterion(int index) {
    if (_criteria.length <= 1) return;
    setState(() {
      _criteria[index].nameController.dispose();
      _criteria[index].descriptionController.dispose();
      _criteria.removeAt(index);
    });
  }

  void _save() {
    if (!_isValid) return;

    final rubric = ScoringRubric(
      id: 'custom_${const Uuid().v4().substring(0, 8)}',
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      isBuiltIn: false,
      criteria: _criteria
          .map((c) => ScoringCriterion(
                name: c.nameController.text.trim(),
                description: c.descriptionController.text.trim(),
                weight: c.weight,
              ))
          .toList(),
    );

    Navigator.pop(context, rubric);
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: BurjColors.deepNavy.withOpacity(0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: Colors.white.withOpacity(0.1)),
          left: BorderSide(color: Colors.white.withOpacity(0.1)),
          right: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) {
          return Padding(
            padding: EdgeInsets.only(bottom: bottomPadding),
            child: Column(
              children: [
                // Handle bar
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Create Rubric',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _isValid ? _save : null,
                        child: Text(
                          'Save',
                          style: TextStyle(
                            color: _isValid
                                ? Colors.white
                                : Colors.white.withOpacity(0.3),
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(color: Colors.white.withOpacity(0.06)),
                // Content
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(20),
                    children: [
                      // Name field
                      _buildLabel('Rubric Name'),
                      const SizedBox(height: 8),
                      _buildTextField(_nameController, 'e.g. My Custom Rubric'),
                      const SizedBox(height: 16),

                      // Description field
                      _buildLabel('Description'),
                      const SizedBox(height: 8),
                      _buildTextField(
                          _descriptionController, 'What this rubric evaluates'),
                      const SizedBox(height: 24),

                      // Criteria
                      Row(
                        children: [
                          _buildLabel('Criteria'),
                          const Spacer(),
                          _buildWeightIndicator(),
                        ],
                      ),
                      const SizedBox(height: 12),

                      ..._criteria.asMap().entries.map((entry) =>
                          _buildCriterionCard(entry.key, entry.value)),

                      const SizedBox(height: 12),
                      GradientButton.outlined(
                        onPressed: _addCriterion,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Criterion'),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        color: BurjColors.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint) {
    return TextField(
      controller: controller,
      style: TextStyle(color: BurjColors.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        filled: true,
        fillColor: Colors.white.withOpacity(0.04),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: BurjColors.accentCyan.withOpacity(0.5)),
        ),
        hintText: hint,
        hintStyle: TextStyle(color: BurjColors.textHint),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _buildWeightIndicator() {
    final total = _totalWeight;
    final isValid = (total - 1.0).abs() < 0.05;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: (isValid ? BurjColors.success : BurjColors.warning)
            .withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Weight: ${total.toStringAsFixed(2)}',
        style: TextStyle(
          color: isValid ? BurjColors.success : BurjColors.warning,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildCriterionCard(int index, _CriterionEntry criterion) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BurjColors.glassFillNested,
        borderRadius: BorderRadius.circular(BurjRadius.nested),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: criterion.nameController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.04),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: BurjColors.accentCyan.withOpacity(0.5)),
                    ),
                    hintText: 'Criterion name',
                    hintStyle: TextStyle(color: BurjColors.textHint),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_criteria.length > 1)
                IconButton(
                  icon: Icon(Icons.close, color: BurjColors.error, size: 18),
                  onPressed: () => _removeCriterion(index),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: criterion.descriptionController,
            style: TextStyle(
                color: BurjColors.textPrimary, fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              filled: true,
              fillColor: Colors.white.withOpacity(0.04),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: BurjColors.accentCyan.withOpacity(0.5)),
              ),
              hintText: 'Description (shown to LLM)',
              hintStyle: TextStyle(color: BurjColors.textHint),
            ),
          ),
          const SizedBox(height: 10),
          // Weight slider
          Row(
            children: [
              Text(
                'Weight:',
                style: TextStyle(
                  color: BurjColors.textSecondary,
                  fontSize: 12,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: BurjColors.accentCyan,
                    inactiveTrackColor: Colors.white.withOpacity(0.08),
                    thumbColor: BurjColors.accentCyan,
                    trackHeight: 3,
                  ),
                  child: Slider(
                    value: criterion.weight,
                    min: 0.05,
                    max: 0.50,
                    divisions: 9,
                    onChanged: (v) {
                      setState(() => criterion.weight = v);
                    },
                  ),
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  criterion.weight.toStringAsFixed(2),
                  style: TextStyle(
                    color: BurjColors.accentCyan,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CriterionEntry {
  final TextEditingController nameController;
  final TextEditingController descriptionController;
  double weight;

  _CriterionEntry({
    required this.nameController,
    required this.descriptionController,
    required this.weight,
  });

  factory _CriterionEntry.empty() => _CriterionEntry(
        nameController: TextEditingController(),
        descriptionController: TextEditingController(),
        weight: 0.20,
      );
}
