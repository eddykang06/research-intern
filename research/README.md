# Project notebook

<!-- Your knowledge base. Agents read this file and must follow it. Replace
every TODO; keep it short and durable. -->

## Goal

TODO: what the project is trying to show, in a paragraph.

## Conventions

TODO: what an agent must know to run anything here, e.g.

- Environment: activate with `TODO` inside each job script.
- Entry points: `TODO` (train, evaluate), configured by `TODO`.
- Invariants agents must preserve: TODO.

## Criteria for choosing experiments

Before training a new method, state the mechanism, its cost, one falsifiable
prediction and a bounded test. Start small before scaling up. Keep diagnostics
distinct from candidate methods.

## Standards of evidence

A claim of improvement needs more than one seed and a comparison against
[`baseline.md`](baseline.md) under its protocol at matched compute. A
difference inside seed variance is not a result; say so and run more seeds.

## Directions

Each direction is a brief in `directions/<slug>.md`, written by the human:
its question, mechanism and first experiment. One agent holds each direction on
its own branch and reports in `experiments/<slug>/README.md`. The host starts
the agent for a brief marked `status: active` and stops it otherwise.

## Retired directions

A direction that met its kill criterion; its branch stays as the record.

| direction | retired | why |
|---|---|---|
