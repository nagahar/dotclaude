#!/bin/sh
echo "start setup dot claude files"

p=`pwd -P`
echo "######start setup .claude######"
ln -s $p/CLAUDE.md ~/.claude/CLAUDE.md
ln -s $p/settings.json ~/.claude/settings.json
ln -s $p/instructions.md ~/.claude/instructions.md
ln -s $p/statusline.sh ~/.claude/statusline.sh
mkdir -p ~/.claude/commands
ln -s $p/commands/takeover.md ~/.claude/commands/takeover.md
ln -s $p/commands/handover.md ~/.claude/commands/handover.md
echo "######finished setup .claude######"
