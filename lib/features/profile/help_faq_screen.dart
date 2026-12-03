import 'package:flutter/material.dart';

class HelpFaqScreen extends StatelessWidget {
  const HelpFaqScreen({
    super.key,
    this.canRestartTutorial = false,
    this.canRestartJourneyTutorial = false,
    this.canRestartDirectoryTutorial = false,
    this.canRestartProfileTutorial = false,
  });

  final bool canRestartTutorial;
  final bool canRestartJourneyTutorial;
  final bool canRestartDirectoryTutorial;
  final bool canRestartProfileTutorial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
          children: [
            const Text(
              'Help & FAQs',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Find answers to common questions about using IDireksyon.',
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 30),

            if (canRestartTutorial) ...[
              _RestartTutorialButton(
                label: 'Restart Home tutorial',
                onPressed: () => Navigator.of(context).pop('home'),
              ),
              const SizedBox(height: 10),
            ],
            if (canRestartJourneyTutorial) ...[
              _RestartTutorialButton(
                label: 'Restart ID Journey tutorial',
                onPressed: () => Navigator.of(context).pop('journey'),
              ),
              const SizedBox(height: 10),
            ],
            if (canRestartDirectoryTutorial) ...[
              _RestartTutorialButton(
                label: 'Restart Directory tutorial',
                onPressed: () => Navigator.of(context).pop('directory'),
              ),
              const SizedBox(height: 10),
            ],
            if (canRestartProfileTutorial) ...[
              _RestartTutorialButton(
                label: 'Restart Profile tutorial',
                onPressed: () => Navigator.of(context).pop('profile'),
              ),
              const SizedBox(height: 10),
            ],

            const _FaqItem(
              question: 'What is IDireksyon?',
              answer:
                  'IDireksyon is an informational app that helps '
                  'you understand government ID requirements, '
                  'organize your documents, and plan which IDs '
                  'to prepare first.',
            ),
            const _FaqItem(
              question: 'How do I check ID requirements?',
              answer:
                  'Open the ID Directory, select a supported '
                  'government ID, and review its listed '
                  'requirements and instructions.',
            ),
            const _FaqItem(
              question: 'What is the ID Journey feature?',
              answer:
                  'The ID Journey suggests an order for preparing '
                  'government IDs based on your available '
                  'documents and selected goal. You can track progress, '
                  'mark requirements as prepared, and manage multiple journeys.',
            ),
            const _FaqItem(
              question: 'How do I manage my documents?',
              answer:
                  'Go to Profile and tap My IDs & Docs. '
                  'You can update the list of IDs and documents '
                  'you already have. The app does not ask you to upload copies.',
            ),
            const _FaqItem(
              question: 'Can IDireksyon apply for IDs on my behalf?',
              answer:
                  'No. IDireksyon only provides guidance. '
                  'You must complete official applications '
                  'through the relevant government agencies.',
            ),
            const _FaqItem(
              question: 'Can I book appointments through the app?',
              answer:
                  'No. IDireksyon does not currently provide '
                  'appointment booking or direct government '
                  'agency transactions.',
            ),
            const _FaqItem(
              question: 'Does IDireksyon require internet?',
              answer:
                  'Some features, including maps and account services, '
                  'require internet. Previously loaded directory information '
                  'and journeys may be available offline. Some preparation '
                  'changes are saved on your device and synced when possible '
                  'after you reconnect.',
            ),
            const _FaqItem(
              question: 'Are the listed requirements always updated?',
              answer:
                  'Requirements and procedures may change. '
                  'Always confirm the latest information '
                  'with the relevant government agency.',
            ),

            const _FaqItem(
              question: 'How do I find a government office?',
              answer:
                  'Open Office Finder from Home to browse offices and their '
                  'details. Location access is optional; directions and maps '
                  'require an internet connection.',
            ),
            const _FaqItem(
              question: 'How do I delete my account?',
              answer:
                  'Go to Profile > Password & security and select Delete account. '
                  'Deletion is permanent. If you cannot sign in, visit '
                  'www.idireksyon.online/account-deletion for instructions.',
            ),
            const _FaqItem(
              question: 'How do I restart a tutorial?',
              answer:
                  'Open Help & FAQs from Profile and select the restart button '
                  'for the Home, ID Journey, Directory, or Profile tutorial.',
            ),

            const SizedBox(height: 30),

            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: colors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'IDireksyon is an academic project '
                      'and is not affiliated with any '
                      'government agency.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RestartTutorialButton extends StatelessWidget {
  const _RestartTutorialButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.replay_rounded,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: colors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FaqItem extends StatelessWidget {
  const _FaqItem({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      children: [
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.fromLTRB(0, 0, 20, 18),
            title: Text(
              question,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            iconColor: colors.primary,
            collapsedIconColor: colors.onSurfaceVariant,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  answer,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 0.6, color: colors.outlineVariant),
      ],
    );
  }
}
