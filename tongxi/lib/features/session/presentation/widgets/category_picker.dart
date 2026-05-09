import 'package:flutter/material.dart';
import 'package:tong_xi/features/session/data/categories.dart';
import 'package:tong_xi/features/session/presentation/widgets/category_chip.dart';

class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: Categories.all
          .map((c) => CategoryChip(
                label: c,
                selected: value == c,
                onTap: () => onChanged(c),
              ))
          .toList(),
    );
  }
}
