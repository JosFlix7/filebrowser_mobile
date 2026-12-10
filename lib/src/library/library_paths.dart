// Quantum paths always use `/`, including on Windows. Do not run these
// through `package:path`, which would rewrite them with backslashes.

/// Absolute source path with a leading slash and no trailing slash.
/// `/`, empty, and `\` all become `/`.
String canonicalPath(String path) {
  var normalized = path.trim().replaceAll('\\', '/');
  if (normalized.isEmpty) return '/';
  if (!normalized.startsWith('/')) normalized = '/$normalized';
  while (normalized.contains('//')) {
    normalized = normalized.replaceAll('//', '/');
  }
  if (normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// Last segment of [path]. The source root `/` is its own name.
String pathBaseName(String path) {
  final canonical = canonicalPath(path);
  if (canonical == '/') return '/';
  return canonical.substring(canonical.lastIndexOf('/') + 1);
}

/// Parent directory of [path]. The parent of `/` and of a top-level segment
/// is `/`.
String parentPath(String path) {
  final canonical = canonicalPath(path);
  final slash = canonical.lastIndexOf('/');
  if (slash <= 0) return '/';
  return canonical.substring(0, slash);
}

/// True when [path] is [root] or a directory nested inside it.
///
/// `/Music` contains `/Music/A` and does not contain `/Music2`.
bool pathIsInside(String root, String path) {
  final base = canonicalPath(root);
  final child = canonicalPath(path);
  if (child == base) return true;
  if (base == '/') return true;
  return child.startsWith('$base/');
}

/// Joins a directory and a child name with a single `/`.
String joinPath(String directory, String name) {
  final child = name.replaceAll('\\', '/');
  if (child.startsWith('/')) return canonicalPath(child);
  final dir = canonicalPath(directory);
  if (dir == '/') return canonicalPath('/$child');
  return canonicalPath('$dir/$child');
}
