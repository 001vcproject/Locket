import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../ui/components.dart';

/// Component gallery (step 3.3 done-check): every shared component
/// in one place for owner review. Sample content only.
class ComponentGalleryPage extends StatelessWidget {
  const ComponentGalleryPage({super.key});

  void _feedback(BuildContext context, String label) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$label زده شد (نمونه)')));
  }

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('گالری کامپوننت‌ها')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            const LocketCard(child: Text('کارت نمونه با متن فارسی')),
            const SizedBox(height: LocketSpace.x4),
            LocketButton(
              label: 'دکمه اصلی',
              onPressed: () => _feedback(context, 'دکمه اصلی'),
            ),
            const SizedBox(height: LocketSpace.x3),
            LocketButton(
              label: 'دکمه دوم',
              kind: LocketButtonKind.secondary,
              onPressed: () => _feedback(context, 'دکمه دوم'),
            ),
            const SizedBox(height: LocketSpace.x3),
            LocketButton(
              label: 'حذف یادداشت',
              kind: LocketButtonKind.destructive,
              onPressed: () => _feedback(context, 'حذف یادداشت'),
            ),
            const SizedBox(height: LocketSpace.x3),
            const LocketButton(
              label: 'در حال ثبت',
              loading: true,
              onPressed: null,
            ),
            const SizedBox(height: LocketSpace.x3),
            const LocketButton(label: 'غیرفعال', onPressed: null),
            const SizedBox(height: LocketSpace.x4),
            Builder(
              builder: (context) => LocketButton(
                label: 'نمایش شیت',
                kind: LocketButtonKind.secondary,
                onPressed: () => showLocketSheet(
                  context,
                  child: const Text('محتوای شیت نمونه'),
                ),
              ),
            ),
            const SizedBox(height: LocketSpace.x4),
            const LocketSkeleton(),
            const LocketEmptyState(
              icon: Icons.note_alt_outlined,
              message: 'هنوز یادداشتی نیست.',
            ),
            LocketErrorState(onRetry: () => _feedback(context, 'تلاش دوباره')),
          ],
        ),
      ),
    );
  }
}
