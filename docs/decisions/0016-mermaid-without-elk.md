# 0016. Mermaid without ELK

Accepted. Supersedes 0015 only on which `mermaid.min.js` is bundled: its version, its checksum, and the ELK layout engine inside it. The rest of 0015 stands. That record is not rewritten.

## Decision

The app bundles no EPL code. ELK (elkjs, EPL 2.0) is gone, and `@mermaid-js/layout-elk` is not added.

`mermaid.min.js` is 11.17.2, byte for byte `dist/mermaid.min.js` from the npm package `mermaid` (SHA-256 `581ed7d74bd9048d0e3a91363927d72ef22942d7722546b27f7cc29e35390eb8`). It is 3,572,661 bytes. 12.4.1 was 5,757,583.

The page, its policy, the network rules, `securityLevel`, and the draw script are unchanged.

## Why this version

The 12.4.1 file was also the official npm build. Mermaid made ELK a dependency and the default layout in 12.0.0, so every 12.x `mermaid.min.js` contains it. 11.17.2 is the last release before that. When this was written it had no open security advisory.

- **13.0.0** has no ELK either. It is a rewrite released on 2026-12-16, its README still calls it a beta, and it moved math labels to a separate plugin. It is the likely next step once it settles.
- **`@mermaid-js/tiny` 12.4.1** has no ELK, but it also has no mindmaps, architecture diagrams, or math.
- **Building 12.x here with ELK stubbed out** would mean a JavaScript toolchain and a file that no longer matches a published one.

## What changes

- Flowcharts, class diagrams, and entity-relationship diagrams are laid out by dagre. Edges are curves, not right angles, and a wide flowchart can come out wider, so its fitted preview is smaller.
- A flowchart, class, or entity-relationship diagram that asks for `layout: elk`, or starts with `flowchart-elk`, is drawn with dagre. A state diagram that asks for ELK is rejected by mermaid and shown as its source under "Diagram could not be rendered". Neither hangs.
- A subgraph or a state nested inside itself is shown as its source. 12.4.1 drew it.
- Agentflow and use case diagrams, new in 12.x, are shown as their source.
