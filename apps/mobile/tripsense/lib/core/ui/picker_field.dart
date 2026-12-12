import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// A button that opens a picker (dates, time) but sits in a form, so it wears
/// the text field's filled shape, radius and type instead of a button's.
ButtonStyle pickerFieldStyle(BuildContext context) => OutlinedButton.styleFrom(
  alignment: Alignment.centerLeft,
  minimumSize: const Size.fromHeight(56),
  backgroundColor: context.colors.muted,
  side: BorderSide(color: context.colors.input),
  textStyle: Theme.of(context).textTheme.bodyLarge,
  foregroundColor: Theme.of(context).colorScheme.onSurface,
  padding: const EdgeInsets.symmetric(horizontal: 14),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.control),
  ),
);
