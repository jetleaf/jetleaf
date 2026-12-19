---
title: Export CSV
description: Return a downloadable CSV with the right headers, correct escaping and bounded memory.
---

# Export CSV

**The problem.** An endpoint needs to return a CSV download, with a file name, the right content type and values that Excel will not mangle.

**What you need.** `jetleaf`, `jetleaf_web`, and a data source.

## The solution

```dart title="lib/export_controller.dart"
@RestController('/api/articles')
class ExportController {
  final ArticleRepository _articles;

  ExportController(this._articles);

  @GetMapping(path: '/export.csv')
  Future<void> export(ServerHttpResponse response) async {
    response.getHeaders()
      ..set(HttpHeaders.CONTENT_TYPE, 'text/csv; charset=utf-8')
      ..set(
        HttpHeaders.CONTENT_DISPOSITION,
        'attachment; filename="articles.csv"',
      );

    final rows = await _articles.findAll();
    final buffer = StringBuffer()..writeln('id,title,slug');

    for (final article in rows) {
      buffer.writeln(
        '${article.id},"${article.title.replaceAll('"', '""')}",${article.slug}',
      );
    }

    response.getBody().writeString(buffer.toString());
  }
}
```

## Why it works

- `Content-Type: text/csv; charset=utf-8` tells the browser and the client what the bytes are.
- `Content-Disposition: attachment` with a filename makes it a download instead of a page.
- A field containing a comma, a quote or a newline must be quoted, and an inner quote is doubled. `"He said ""hi"""` is one field.
- Writing through `ServerHttpResponse` bypasses content negotiation. You are the one choosing the representation.
- `findAll()` is fine for a small table. For a large one, it is not.

## Variation: bound the memory

For a large export, stream rows and write in chunks instead of building one string:

```dart title="lib/export_controller.dart"
final body = response.getBody();

body.writeString('id,title,slug\\n');

await for (final article in _articles.streamAll()) {
  body.writeString('${article.id},"${article.title}",${article.slug}\\n');
}
```

If the repository cannot stream, page through it with `PageRequest` and write each page. The response is the same, and memory stays bounded.

For JSON instead of CSV, see [Responses](../../web/responses.md).
