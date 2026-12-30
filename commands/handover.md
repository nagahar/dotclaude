# セッション引き継ぎノート生成 + wiki 保存（handover）

セッション終了時や作業の区切りで、**引き継ぎノートの生成と wiki への保存を一括で行う**。`/takeover` の対となるコマンド。

成果物は2つ。役割が違うので統合しない。

- **引き継ぎノート**（プロジェクトの `.claude/handovers/`）— 次のセッションが作業を再開するための状態スナップショット
- **wiki ノート**（Obsidian vault `~/IKWELL/mybrain`）— プロジェクトを越えて再利用する知見

両者は相互リンクで行き来できるようにする。

引数: `$ARGUMENTS`（省略可）

- テーマ名を指定するとファイル名に付与され、`/takeover <テーマ>` で呼び出しやすくなる
- `--no-save`（別名 `nosave` / `handoverのみ`）を含めると wiki 保存をスキップし、引き継ぎノートだけを書く。残りの語をテーマ名として扱う
- `--save-only`（別名 `saveonly` / `wikiのみ`）を含めると引き継ぎノート生成をスキップし、wiki ノートだけを書く。残りの語をテーマ名として扱う
- 例: `/handover --no-save auth-refactor` → テーマは `auth-refactor`、wiki 保存なし
- 例: `/handover --save-only 環境変数が消える件` → wiki ノートのみ。セッション途中で気づきを1件だけ記録したいときに使う
- `--no-save` と `--save-only` の同時指定は矛盾するので、その場合は実行せずどちらの意図か確認する

## 手順

1. 今回のセッションで行ったことを振り返る
   - 会話履歴、変更したファイル、実行したコマンドを根拠にする
   - Git リポジトリなら `git status` / `git log --oneline` / `git diff --stat` で実際の変更を確認する
2. プロジェクトルートの `.claude/handovers/` ディレクトリが存在しない場合は作成し、**引き継ぎノートのファイル名を先に確定する**（この時点ではまだ書かない。wiki ノートから参照するためにパスが必要）。`--save-only` 指定時はこの手順を丸ごと飛ばす
   - 引数なし: `YYYY-MM-DD_HHmm.md`（例: `2026-02-17_1430.md`）
   - 引数あり: `YYYY-MM-DD_HHmm_<テーマ>.md`（例: `2026-02-17_1430_auth-refactor.md`）
   - 日時は実際の現在時刻を使う（`date +%Y-%m-%d_%H%M`）
   - 同名が既に存在する場合は末尾に `_2` などの連番を付与する
3. **wiki に保存する**（`--no-save` 指定時、および後述の Skip 基準に該当する場合は飛ばす）
4. **引き継ぎノートを書き出す**（`--save-only` 指定時は飛ばす）
5. 引き継ぎノートのパス、wiki ノートのパス（またはスキップ理由）、「次にやること」の先頭数件を簡潔に報告する。`--save-only` 時は wiki ノートのパスのみ報告する

## 手順3の詳細: wiki 保存

`save` スキルのワークフローをそのまま実行する。フォルダ判定・frontmatter・`index.md` / `log.md` / `hot.md` の更新・ロック・transport は**すべて `save` スキルの記述に従う**（ここには再掲しない）。

- `save` スキルが利用可能ならそれを読んで実行する
- **vault 外のプロジェクトから呼ばれた場合も同じ手順を使う**。`~/IKWELL/mybrain/.claude/skills/save/SKILL.md` を絶対パスで Read し、vault ルートを `~/IKWELL/mybrain` として同じワークフローを実行する。`scripts/wiki-lock.sh` などの補助スクリプトも vault の絶対パスで叩く
- ノートの置き先は**実在するフォルダ**を使う（`wiki/learning/`・`wiki/meta/`・`wiki/questions/`・`wiki/sources/` など）。SKILL.md の表にある `wiki/concepts/`・`wiki/sessions/` は現状の vault には存在しないので、concept 相当は `wiki/learning/`、session / decision 相当は `wiki/meta/` に置く
- 該当する既存ページがあるなら**新規作成せず既存ページに節を追加する**

### プロジェクト追跡フィールド（必須）

`save` スキルの frontmatter テンプレートには無いが、**どのプロジェクトで得た知見かを後から辿れるように以下を必ず追加する**。これが無いと `wiki/learning/` のノートが出所不明になる。

値は依存関係が無いので**1回の Bash 呼び出しでまとめて取得する**（ツールコール往復を減らしトークンを節約するため）。

```bash
proj_remote=$(git remote get-url origin 2>/dev/null)
project_name=$([ -n "$proj_remote" ] && basename -s .git "$proj_remote" || basename "$(pwd)")
project_path=$(pwd)
project_slug=$(echo "$project_name" | tr '[:upper:]' '[:lower:]' | tr ' _' '--')
echo "PROJECT_NAME=$project_name"
echo "PROJECT_PATH=$project_path"
echo "PROJECT_SLUG=$project_slug"

if [ -x ~/IKWELL/mybrain/scripts/allocate-address.sh ] && [ -d ~/IKWELL/mybrain/.vault-meta ]; then
  echo "ADDR=$(~/IKWELL/mybrain/scripts/allocate-address.sh 2>/dev/null)"
fi
```

取得した値を frontmatter に反映する。

```yaml
tags:
  - project/<project_slug>   # 置き先フォルダによらず必ず付ける
  - learning                 # wiki/learning/ に置く場合のみ追加する
project: "<project_name>"
project_path: "<project_path>"
address: c-NNNNNN            # 採番できた場合のみ。失敗しても致命的ではないので省略して先に進む
```

**`.vault-meta/address-counter.txt` を Write / Edit ツールで直接書き換えないこと。** 採番は必ず `allocate-address.sh` 経由で行う（スクリプトがカウンタの読み取り・インクリメント・書き戻しを一体で行うため、手で触ると番号の重複や飛びが起きる）。

なお `python3 scripts/wiki-mode.py route` は `learning` type を受け付けない（有効値は `source` / `entity` / `concept` / `session` / `research`）。`wiki/learning/` への振り分けは上記のとおりこのコマンド側の判断で行う。

### 引き継ぎノートへの参照

引き継ぎノートへの参照を必ず入れる。

- wiki ノート frontmatter の `sources:` に `- "<プロジェクト名>: .claude/handovers/<ファイル名>.md"`
- `wiki/log.md` エントリの `- From:` 行にも同じパスを書く

`--save-only` 指定時は引き継ぎノートが存在しないので、代わりに以下とする。

- frontmatter の `sources:` は省略する（存在しないパスを書かない）
- `wiki/log.md` の `- From:` 行は `<プロジェクト名>: セッション中の記録（引き継ぎノートなし）` と書く

## 引き継ぎノートの構成

H1 は `# セッション引き継ぎ: <テーマ>`。その直下にメタ行を置く。

```
- **日付**: YYYY-MM-DD（前セッションからの続きならその旨と前ノート名）
- **テーマ**: 今回の主題を1行で
- **状態**: 完了 / 途中 / 未検証 などを1行で
- **wiki**: [[ノートタイトル]] — `wiki/<folder>/<file>.md`
```

`--no-save` や Skip 基準で保存しなかった場合、`- **wiki**: 保存なし（理由）` と書く。

以下のセクションを必ず含める。該当なしのセクションは「なし」と記載する。

### 今回やったこと

- 作業内容と進捗を箇条書きで
- 完了 / 未検証 / 途中 のどれかが分かるように書く

### 決定事項

- 確定した設計判断、方針、ルールなど

### 捨てた選択肢と理由

- 検討したが採用しなかったアプローチとその理由

### ハマりどころ

- 詰まったポイント、エラー、想定外の挙動など

### 学び

- 今回得られた知見、気づき

### 次にやること

- 未完了のタスク、次のセッションで着手すべきこと
- 優先度がわかるように書く

### 関連ファイル

- 今回触った主要ファイルのパス一覧（プロジェクトルートからの相対パス）
- wiki ノートはここには書かない。冒頭のメタ行に集約する

## ルール

- 簡潔に書く。箇条書き中心
- 推測や曖昧な表現は避け、事実ベースで書く。未確認のことは「未検証」と明記する
- 「捨てた選択肢と理由」は特に重要。次のセッションで同じ議論を繰り返さないために書く
- コードの再掲はしない。ファイルパスと要点で示す（`/takeover` 側が実ファイルを読む）
- 秘密情報（APIキー、トークン、認証情報）はノートに書かない
- wiki 保存は `save` スキルの Skip 基準に従う。機械的な作業だけで残す知見が無いセッションは wiki 保存を飛ばし、引き継ぎノートだけ書く。**飛ばした場合は理由を必ず報告する**（黙って省略しない）
- `--save-only` 指定時に Skip 基準へ該当した場合は、何も書かずに理由だけ報告する（引き継ぎノートで代替しない）
- wiki ノートは宣言的現在形（`save` スキルの Writing Style）、引き継ぎノートは事実ベースの箇条書き

## 品質を落とさないための制約

一括化の最大のリスクは、wiki ノートが「引き継ぎノートのついで」になって単独 `/save` より薄くなること。以下を守る。

- **wiki 保存フェーズは単独 `/save` と同一基準で実行する。** 「引き継ぎノートにも書くから」という理由で手順を省略しない。特に以下は省略禁止
  - ノート名の確認（save Step 2）— 一括でも自動命名で済ませず、既定案を提示して確認を取る
  - 既存ページの探索 — 重複ページを作らないため、Glob / Grep で既存ページを必ず探す
  - `index.md` / `log.md` / `hot.md` の3点更新とロック取得
- **重複回避は引き継ぎノート側から削る。** 両ノートに同じ話題が出るとき、詳細を持つのは wiki ノート。引き継ぎノートは `[[wikilink]]` で参照して短く済ませる。逆向き（wiki を削って引き継ぎノートに寄せる）は禁止
- **wiki ノートはそれ単体で読めるように書く。** 引き継ぎノートを読まないと意味が通らない書き方をしない
- **簡略版の保存経路を作らない。** vault 外から呼ばれても SKILL.md を絶対パスで読んで同じ手順を踏む
- **wiki 保存 → 引き継ぎノート生成の順を守る。** wiki ノートを先に完成させることで、引き継ぎノートの要約に引きずられずに書ける
- **`--save-only` でも wiki 保存フェーズの手順は一切省略しない。** 「単発の気づきだから軽く」は禁止。ノート名の確認・既存ページの探索・3点更新とロック・プロジェクト追跡フィールドはすべて通常時と同じに実行する
