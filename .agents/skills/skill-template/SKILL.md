---
name: skill-template
description: Starter structure for authoring a new hackathon agent skill.
  Use when creating a new skill in .agents/skills/ and you need a consistent
  layout for inputs, instructions, outputs, and review criteria.
---

# Skill title

## Inputs
- Required: file or data, with its format and columns
- Optional: anything that changes what the Skill does

## Tools and resources
- Packages to use
- Bundled scripts, reference files or templates
- Data sources or connections needed

## Instructions
1. First step, with the reason if it is not obvious.
2. Next step.
3. When to stop and tell the user (for example too few cases).

## Outputs
- What is produced, with its format and where it is saved
- What must be reported with it (assumptions, sources, choices made)

## Success criteria
- Three to five checks that can be made from the outputs

## Limitations and human review
- Known limits and assumptions
- What a person must check before the output is used