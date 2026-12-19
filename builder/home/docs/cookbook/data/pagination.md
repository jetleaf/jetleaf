---
title: Return a page without loading the table
description: A bounded, sortable paging endpoint with PageRequest, Page and a serializable response DTO.
---

# Return a page without loading the table

**The problem.** An endpoint returns every row of a growing table, so the response gets slower and larger every week.

**What you need.** `jetleaf`, `jetleaf_web`, `jetleaf_data`, and a repository that extends `JetleafRepository<T, ID>`.

## The solution

```dart title="lib/article_controller.dart"
const sortable = {'title', 'createdAt'};

@RestController('/api/articles')
class ArticleController {
  final ArticleRepository _articles;

  ArticleController(this._articles);

  @GetMapping()
  Future<ArticlePage> list(
    @RequestParam(value: 'page', required: false, defaultValue: '0') int page,
    @RequestParam(value: 'size', required: false, defaultValue: '20') int size,
    @RequestParam(value: 'sort', required: false) String? sort,
  ) async {
    final safePage = page < 0 ? 0 : page;
    final safeSize = size.clamp(1, 100);

    final orders = sort != null && sortable.contains(sort)
        ? [SortOrder.by(sort)]
        : <SortOrder>[];

    final result = await _articles.findPage(
      PageRequest(safePage, safeSize, Sort.by(orders)),
    );

    return ArticlePage.from(result);
  }
}
```

```dart title="lib/article_repository.dart"
@Repository()
class ArticleRepository extends JetleafRepository<Article, String> {}
```

```dart title="lib/article_page.dart"
class ArticlePage {
  final List<Article> content;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;

  const ArticlePage({
    required this.content,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.totalPages,
  });

  factory ArticlePage.from(Page<Article> source) => ArticlePage(
        content: source.getContent(),
        page: source.getNumber(),
        size: source.getSize(),
        totalElements: source.getTotalElements(),
        totalPages: source.getTotalPages(),
      );
}
```

## Why it works

- `PageRequest` becomes a limit and offset in the query, so the database returns one page, not the table.
- `size` is clamped. A client cannot ask for ten million rows.
- `sort` is checked against an allowlist. A client-supplied column name would otherwise reach the query.
- `Page` carries the content and the totals: `getNumber`, `getSize`, `getTotalElements`, `getTotalPages` and `getContent`.
- The DTO keeps the JSON shape yours instead of exposing a framework type.

Also index the columns you filter and sort on. Paging does not make a full table scan fast.

## Variation: cursor paging

Deep pages get slower with offset paging, because the database still skips the earlier rows. A cursor on `(createdAt, id)` avoids the skip:

```text
WHERE (created_at, id) < (:createdAt, :id) ORDER BY created_at DESC, id DESC LIMIT :size
```

The trade-off: no random page access, only next and previous.
