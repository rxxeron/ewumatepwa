import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_form.dart';

/// A cover page holds up to 6 students: the lead and 5 more.
const int maxCoverMembers = 5;

/// Covers that can list a group.
const Set<String> groupCoverTemplates = {
  'mps_assignment',
  'group_project',
  'term_paper',
  'physics_lab',
};

/// Covers that are always for a group; the others can also be done alone.
int minCoverMembers(String template) =>
    template == 'mps_assignment' || template == 'group_project' ? 1 : 0;

/// A student other than the lead.
class CoverMember {
  CoverMember({this.program = '', this.dept = ''});

  final Key key = UniqueKey();
  String name = '';
  String id = '';
  String program;
  String dept;

  Map<String, String> toJson() => {
        'name': name.trim(),
        'id': id.trim(),
        'program': program,
        'dept': dept,
      };
}

// The PDF's font has no other letters (Bangla would print as boxes).
final RegExp _unprintable =
    RegExp('[^\t\n\r\u0020-\u007E\u00A0-\u00FF\u2013\u2014\u2018\u2019\u201C\u201D\u2022\u2026]');

String? coverText(String? value, {bool required = false}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return required ? 'Required' : null;
  return _unprintable.hasMatch(text) ? 'Use English letters' : null;
}

/// One other student on the cover: name, ID and programme.
class CoverMemberCard extends StatelessWidget {
  const CoverMemberCard({
    super.key,
    required this.number,
    required this.member,
    required this.programs,
    required this.onProgram,
    this.onRemove,
  });

  /// 2 for the first one after the lead.
  final int number;
  final CoverMember member;
  final List<Map<String, dynamic>> programs;
  final ValueChanged<String> onProgram;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: EwuSpace.sm),
      child: EwuFieldCard(
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                Expanded(child: Text('Student $number', style: EwuText.body(c.textPrimary, weight: FontWeight.w600))),
                if (onRemove != null)
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: c.textSecondary, size: 20),
                    tooltip: 'Remove student $number',
                    onPressed: onRemove,
                  ),
              ],
            ),
          ),
          EwuField(
            label: 'Full name',
            initialValue: member.name,
            capitalization: TextCapitalization.words,
            onChanged: (v) => member.name = v,
            validator: (v) => coverText(v, required: true),
          ),
          EwuFieldPair(
            EwuField(
              label: 'Student ID',
              initialValue: member.id,
              onChanged: (v) => member.id = v,
              validator: (v) => coverText(v, required: true),
            ),
            EwuSelect<String>(
              label: 'Programme',
              value: programCodeOf(programs, member.program),
              items: programItems(programs),
              onChanged: onProgram,
            ),
            firstFlex: 3,
          ),
        ],
      ),
    );
  }
}

Map<String, String> programItems(List<Map<String, dynamic>> programs) =>
    {for (final p in programs) '${p['program_code']}': '${p['program_code']}'};

String? programCodeOf(List<Map<String, dynamic>> programs, String name) =>
    programs.where((p) => p['name'] == name).firstOrNull?['program_code']?.toString();
