#!/bin/sh
# Mac and Linux: link .claude/skills to .agents/skills so that Claude Code
# reads the same skills as the other tools. Run once after cloning:
#   sh setup.sh
set -e
cd "$(dirname "$0")"

mkdir -p .agents/skills .claude

if [ -e .claude/skills ] || [ -L .claude/skills ]; then
  echo ".claude/skills already exists, nothing to do."
else
  ln -s ../.agents/skills .claude/skills
  echo "Linked .claude/skills to .agents/skills."
fi
