import 'package:flutter/material.dart';
import '../../../core/theme/ewu_theme_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/repositories/academic_data_repository.dart';
import '../../../core/services/storage_service.dart';
import '../data/onboarding_repository.dart';
import '../../../core/theme/ewu_tokens.dart';
import '../../../core/widgets/primitives/ewu_form.dart';
import '../../../core/widgets/primitives/ewu_pill_button.dart';
import '../../../core/utils/error_utils.dart';
import '../../advising/advising_routes.dart';
import 'package:flutter/services.dart';
import '../../../core/utils/formatters.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  /// True as a step of the onboarding stepper, which owns the background.
  final bool embedded;

  /// Called once the profile is saved.
  final VoidCallback onDone;
  const ProfileSetupScreen({super.key, required this.onDone, this.embedded = false});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nickController = TextEditingController();
  final _idController = TextEditingController();
  
  final StorageService _storageService = StorageService();
  XFile? _imageFile;
  Uint8List? _imageBytes;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadExistingData();
  }

  Future<void> _loadExistingData() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    
    try {
      // Local copy first; online read until the user scope has synced (handle_new_user already created the row)
      final profileData = await ref.read(academicDataRepositoryProvider).profile();

      if (profileData != null && mounted) {
        setState(() {
          _nameController.text = profileData['full_name'] ?? user.userMetadata?['full_name'] ?? '';
          _nickController.text = profileData['nickname'] ?? user.userMetadata?['nickname'] ?? '';
          _idController.text = profileData['student_id'] ?? user.userMetadata?['studentId'] ?? '';
        });
      } else {
        // Fallback to metadata
        _nameController.text = user.userMetadata?['full_name'] ?? '';
        _nickController.text = user.userMetadata?['nickname'] ?? '';
        _idController.text = user.userMetadata?['studentId'] ?? '';
      }
    } catch (e) {
      debugPrint("Error loading profile data: $e");
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 60);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageFile = picked;
        _imageBytes = bytes;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nickController.dispose();
    _idController.dispose();
    super.dispose();
  }

  Future<void> _saveAndContinue() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final repo = ref.read(onboardingRepositoryProvider);

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception("Session expired");

      String? photoUrl;
      if (_imageFile != null) {
        photoUrl = await _storageService.uploadProfileImage(_imageFile!, user.id);
      }

      await repo.saveProfileDetails(
            fullName: _nameController.text.trim(),
            nickname: _nickController.text.trim(),
            studentId: _idController.text.trim(),
            photoUrl: photoUrl,
          );
      
      if (mounted) widget.onDone();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AuthErrorUtils.getFriendlyMessage(e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    final name = _nameController.text.trim();
    final initials = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return Form(
      key: _formKey,
      child: EwuFormPage(
        embedded: widget.embedded,
        bottom: [
          EwuPillButton(
            label: 'Continue',
            height: 52,
            isLoading: _isSaving,
            onPressed: _isSaving ? null : _saveAndContinue,
          ),
        ],
        children: [
          Text('Tell us who you are', style: EwuText.display(c.textPrimary)),
          const SizedBox(height: EwuSpace.xxs),
          Text('Your name and ID appear on cover pages.', style: EwuText.body(c.textSecondary)),
          const SizedBox(height: EwuSpace.md),
          PortalImportButton(onTap: () => context.push(AdvisingHub.tab(AdvisingHubTab.portal))),
          const SizedBox(height: EwuSpace.xs),
          Text('Fills in everything at once. Or do it yourself below.',
              textAlign: TextAlign.center, style: EwuText.label(c.textSecondary, weight: FontWeight.w400)),
          const SizedBox(height: EwuSpace.lg),
          Center(
            child: Semantics(
              button: true,
              label: _imageBytes == null ? 'Add a photo' : 'Change the photo',
              excludeSemantics: true,
              child: InkWell(
                onTap: _pickImage,
                borderRadius: BorderRadius.circular(EwuRadius.card),
                child: Padding(
                  padding: const EdgeInsets.all(EwuSpace.xs),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: c.accentTint,
                        backgroundImage: _imageBytes == null ? null : MemoryImage(_imageBytes!),
                        child: _imageBytes != null
                            ? null
                            : initials.isEmpty
                                ? Icon(Icons.person_outline_rounded, size: 36, color: c.accent)
                                : Text(initials, style: EwuText.title(c.accent)),
                      ),
                      const SizedBox(height: EwuSpace.xs),
                      Text(_imageBytes == null ? 'Add a photo' : 'Change the photo',
                          style: EwuText.label(c.accent)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: EwuSpace.sm),
          EwuField(
            label: 'Full name',
            icon: Icons.person_outline_rounded,
            controller: _nameController,
            capitalization: TextCapitalization.words,
            action: TextInputAction.next,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
          ),
          EwuField(
            label: 'What should we call you?',
            icon: Icons.waving_hand_outlined,
            controller: _nickController,
            hint: 'Your nickname',
            capitalization: TextCapitalization.words,
            action: TextInputAction.next,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a short name' : null,
          ),
          EwuField(
            label: 'Student ID',
            icon: Icons.tag_rounded,
            controller: _idController,
            hint: '2025-1-50-000',
            keyboardType: TextInputType.number,
            formatters: [StudentIdFormatter()],
            validator: studentIdError,
          ),
        ],
      ),
    );
  }
}

/// The tinted button that opens Portal Sync during set-up.
class PortalImportButton extends StatelessWidget {
  final VoidCallback onTap;
  const PortalImportButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.ewuColors;
    return Material(
      color: c.accentTint,
      borderRadius: BorderRadius.circular(EwuRadius.control),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: EwuSpace.md),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cloud_sync_outlined, size: 20, color: c.accent),
              const SizedBox(width: EwuSpace.xs),
              Flexible(child: Text('Import from the portal', style: EwuText.label(c.accent))),
            ],
          ),
        ),
      ),
    );
  }
}
