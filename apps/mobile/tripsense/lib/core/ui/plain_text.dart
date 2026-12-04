/// Removes the markdown the AI planner leaves in free text (`**bold**`,
/// `[label](#place:id)` links) so it never shows as raw syntax in the UI.
String plainText(String input) => input
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!)
    .replaceAll('**', '')
    .trim();
