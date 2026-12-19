import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/glass_kit.dart';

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

typedef CoverDecoration = InputDecoration Function({
  required String labelText,
  String? hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
});

/// The "Group Members" card of the cover page form.
class CoverMembersCard extends StatelessWidget {
  const CoverMembersCard({
    super.key,
    required this.members,
    required this.minMembers,
    required this.programs,
    required this.departments,
    required this.decoration,
    required this.onAdd,
    required this.onRemove,
    required this.onProgram,
    required this.onDept,
  });

  final List<CoverMember> members;
  final int minMembers;
  final List<Map<String, dynamic>> programs;
  final List<String> departments;
  final CoverDecoration decoration;
  final VoidCallback onAdd;
  final void Function(CoverMember) onRemove;
  final void Function(CoverMember, String code) onProgram;
  final void Function(CoverMember, String dept) onDept;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryCyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.primaryCyan.withValues(alpha: 0.25)),
                ),
                child: const Icon(Icons.group_add_rounded, color: AppColors.primaryCyan, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Group Members',
                      style: GoogleFonts.sora(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      minMembers > 0 ? 'Groups of 2 to 6, including you' : 'Optional, up to 6 including you',
                      style: GoogleFonts.sora(fontSize: 11, color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
              Text(
                '${members.length + 1} of ${maxCoverMembers + 1}',
                style: GoogleFonts.sora(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryCyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final (index, member) in members.indexed) _memberCard(context, index, member),
          if (members.length < maxCoverMembers)
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: Text('Add member', style: GoogleFonts.sora(fontWeight: FontWeight.w600)),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryCyan,
                  backgroundColor: AppColors.primaryCyan.withValues(alpha: 0.1),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _memberCard(BuildContext context, int index, CoverMember member) {
    final textStyle = GoogleFonts.sora(color: Colors.white, fontSize: 13);
    final program = programs.where((p) => p['name'] == member.program).firstOrNull;
    return Container(
      key: member.key,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(canvasColor: AppColors.surfaceNavyBlue),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Member ${index + 2}',
                  style: GoogleFonts.sora(
                    color: AppColors.primaryCyan,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                if (members.length > minMembers)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                    tooltip: 'Remove member ${index + 2}',
                    onPressed: () => onRemove(member),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              style: textStyle,
              decoration: decoration(labelText: 'Full Name'),
              initialValue: member.name,
              textCapitalization: TextCapitalization.words,
              onChanged: (v) => member.name = v,
              validator: (v) => coverText(v, required: true),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    style: textStyle,
                    decoration: decoration(labelText: 'Student ID'),
                    initialValue: member.id,
                    onChanged: (v) => member.id = v,
                    validator: (v) => coverText(v, required: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: decoration(labelText: 'Program'),
                    dropdownColor: AppColors.surfaceNavyBlue,
                    style: textStyle,
                    initialValue: program?['program_code']?.toString(),
                    items: [
                      for (final p in programs)
                        DropdownMenuItem(
                          value: p['program_code'].toString(),
                          child: Text(
                            p['program_code'].toString(),
                            style: GoogleFonts.sora(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) onProgram(member, v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('dept_${member.dept}'),
              isExpanded: true,
              decoration: decoration(labelText: 'Department'),
              dropdownColor: AppColors.surfaceNavyBlue,
              style: GoogleFonts.sora(color: Colors.white, fontSize: 12),
              initialValue: departments.contains(member.dept) ? member.dept : null,
              items: [
                for (final d in departments)
                  DropdownMenuItem(
                    value: d,
                    child: Text(d, style: GoogleFonts.sora(fontSize: 12), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onDept(member, v);
              },
            ),
          ],
        ),
      ),
    );
  }
}
