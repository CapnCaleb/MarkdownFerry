# 0017. Mermaid 13, and permissive licenses only

Accepted. Supersedes 0016 on which `mermaid.min.js` is bundled and on how sources that ask for ELK, self-nested groups, and the 12.x diagram types are drawn. Its rule that no EPL code ships is widened below. The rest of 0015 stands. Those records are not rewritten.

## Decision

### Licenses

MarkdownFerry is MIT and always free. Tips may come later. It is never paid. Everything bundled or linked is MIT or another permissive license: MIT, ISC, BSD, or Apache 2.0. No EPL, GPL, LGPL, MPL, or other copyleft code is added. A library offered under a choice of licenses is fine when one of them is permissive.

### Mermaid 13.0.0

`mermaid.min.js` is 13.0.0, byte for byte `dist/mermaid.min.js` from the npm package `mermaid` (SHA-256 `bf855332d909c8a5ec994c173e012110dea009ff1fc5d562cd736a76d4971bc5`). It is 2,661,855 bytes. 11.17.2 was 3,572,661. `@mermaid-js/layout-elk` and `mermaid-max` are not added.

It is a rewrite with no third-party runtime dependencies. ELK, dagre, D3, Cytoscape, KaTeX, and DOMPurify are gone. The few routines it ported are MIT, ISC, or BSD, and their notices are in the comment at the top of the file, which ships inside the app.

Every first-party diagram type is inside the one file. It has no dynamic import, `fetch` call, or worker, so a type that loads on first use needs nothing from the network or from another resource.

### The page

The browser global is still `mermaid`, and `initialize` and `render` take what they took before. `securityLevel` stays `strict`. The page, its policy, the network rules, the data store, and the time limit are unchanged.

### Colors

The theme is still `base` with our variables. Each diagram type now names some colors of its own, so `MermaidThemeVariables` also sets entity rows, packet blocks, radar rings, and treemap labels. Two names mermaid no longer reads are gone. Bar and line charts take their colors as one list, `plotColorArray`, which the draw script builds from the pie colors.

## Why

0016 chose 11.17.2 because 13.0.0 was days old. The owner chose 13.0.0: it is smaller, it has the 12.x diagram types, and its license list is short. Its README still calls it a beta, and npm's `latest` tag was 12.x when this was written. The file is pinned here, so a later release changes nothing until it is bundled.

## What changes from 11.17.2

- Flowchart, class, state, and entity-relationship edges are right-angled with rounded corners, not curves.
- A diagram that asks for ELK, a state diagram included, is drawn with the default layout.
- A subgraph or a state nested inside itself, use case diagrams, and agentflow diagrams are drawn. 0016 listed all three as shown as source.
- Math labels (`$$x^2$$`) are drawn as their raw text. Mermaid moved math to a separate plugin, which is not bundled.
