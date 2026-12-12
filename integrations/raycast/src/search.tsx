import {
  Action,
  ActionPanel,
  Color,
  Icon,
  List,
  Toast,
  closeMainWindow,
  showToast,
} from "@raycast/api";
import { useEffect, useState } from "react";
import { execFile } from "node:child_process";
import { existsSync } from "node:fs";
import { promisify } from "node:util";

type Entry = {
  id: string;
  title: string;
  content: string;
  kind: "link" | "prompt";
  category: string;
  pinned: boolean;
};
type Results = {
  items: Entry[];
  total: number;
  categories: string[];
  labels: Record<string, string>;
};

const executable =
  "/opt/homebrew/opt/openmenu/OpenMenu.app/Contents/MacOS/OpenMenu";
const execute = promisify(execFile);
const project = "https://github.com/cleanwk/openMenu";

async function navigate(target: string) {
  try {
    await closeMainWindow();
    await execute(executable, ["--launcher", "run", target]);
  } catch {
    await showToast({
      style: Toast.Style.Failure,
      title: "Could not open OpenMenu",
    });
  }
}

// Render the entire value as literal code, including Markdown image syntax.
function literal(value: string) {
  const fence = "~".repeat(
    1 + (value.match(/~+/g) ?? []).reduce((n, s) => Math.max(n, s.length), 2),
  );
  return fence + "\n" + value + "\n" + fence;
}

function LibraryActions({ labels: l }: { labels: Results["labels"] }) {
  return (
    <ActionPanel.Section>
      <Action
        title={l["新建提示词"]}
        icon={Icon.Text}
        onAction={() => navigate("new/prompt")}
      />
      <Action
        title={l["收藏链接"]}
        icon={Icon.Link}
        onAction={() => navigate("new/link")}
      />
      <Action
        title={l["搜索与管理…"]}
        icon={Icon.Gear}
        onAction={() => navigate("manage")}
      />
    </ActionPanel.Section>
  );
}

export default function Search() {
  const [query, setQuery] = useState("");
  const [scope, setScope] = useState("all");
  const [result, setResult] = useState<Results>();
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string>();
  const [revision, reload] = useState(0);
  useEffect(() => {
    const controller = new AbortController();
    const { signal } = controller;
    setLoading(true);
    setError(undefined);
    const timer = setTimeout(
      async () => {
        try {
          const args = ["--launcher", "raycast", query];
          if (scope !== "all") args.push(scope.slice(1));
          const { stdout } = await execute(executable, args, {
            signal,
            maxBuffer: 64 * 1024 * 1024,
            timeout: 10000,
          });
          if (signal.aborted) return;
          const next: Results = JSON.parse(stdout);
          if (
            scope.length > 1 &&
            scope !== "all" &&
            !next.categories.includes(scope.slice(1))
          )
            setScope("all");
          setResult(next);
        } catch {
          if (!signal.aborted)
            setError(
              existsSync(executable)
                ? "Could not read OpenMenu. Check your library or update OpenMenu."
                : "Install OpenMenu with Homebrew",
            );
        } finally {
          if (!signal.aborted) setLoading(false);
        }
      },
      query ? 65 : 0,
    );
    return () => {
      clearTimeout(timer);
      controller.abort();
    };
  }, [query, scope, revision]);
  if (error)
    return (
      <List>
        <List.EmptyView
          icon={Icon.ExclamationMark}
          title={error}
          actions={
            <ActionPanel>
              <Action
                title="Retry"
                icon={Icon.ArrowClockwise}
                onAction={() => reload((n) => n + 1)}
              />
              <Action.CopyToClipboard
                title="Copy Install Command"
                content="brew install --formula cleanwk/tap/openmenu"
              />
              <Action.OpenInBrowser
                title="Open Installation Guide"
                url={project}
              />
            </ActionPanel>
          }
        />
      </List>
    );
  const l = result?.labels;
  const rows = loading ? [] : (result?.items ?? []);
  return (
    <List
      filtering={false}
      searchText={query}
      isLoading={loading}
      isShowingDetail={rows.length > 0}
      searchBarPlaceholder={l?.["搜索提示词和链接"] ?? "Search OpenMenu"}
      onSearchTextChange={setQuery}
      searchBarAccessory={
        result && l ? (
          <List.Dropdown
            tooltip={l["按分类筛选"]}
            value={scope}
            onChange={setScope}
          >
            <List.Dropdown.Item
              title={l["全部收藏"]}
              value="all"
              icon={Icon.Tray}
            />
            {result.categories.map((c) => (
              <List.Dropdown.Item
                key={c}
                title={c}
                value={"#" + c}
                icon={Icon.Folder}
              />
            ))}
            <List.Dropdown.Item
              title={l["未分类"]}
              value="#"
              icon={Icon.Document}
            />
          </List.Dropdown>
        ) : undefined
      }
    >
      {!loading && l && !rows.length && (
        <List.EmptyView
          icon={{ source: "icon.png" }}
          title={
            l[query.trim() || scope !== "all" ? "没有找到匹配项" : "没有收藏"]
          }
          actions={
            <ActionPanel>
              <LibraryActions labels={l} />
            </ActionPanel>
          }
        />
      )}
      {result && l && rows.length > 0 && (
        <List.Section
          title={result.total > rows.length ? l["请缩小搜索范围"] : undefined}
          subtitle={
            result.total > rows.length
              ? rows.length + " / " + result.total
              : undefined
          }
        >
          {rows.map((row) => {
            const link = row.kind === "link";
            return (
              <List.Item
                key={row.id}
                id={row.id}
                title={row.title}
                icon={{
                  source: link ? Icon.Link : Icon.Text,
                  tintColor: link ? Color.Blue : Color.Purple,
                }}
                accessories={
                  row.pinned ? [{ icon: Icon.Pin, tooltip: l["置顶"] }] : []
                }
                detail={
                  <List.Item.Detail
                    markdown={literal(row.content)}
                    metadata={
                      <List.Item.Detail.Metadata>
                        <List.Item.Detail.Metadata.Label
                          title={l[link ? "链接" : "提示词"]}
                          text={row.category || l["未分类"]}
                        />
                      </List.Item.Detail.Metadata>
                    }
                  />
                }
                actions={
                  <ActionPanel>
                    {link && (
                      <Action.OpenInBrowser
                        title={l["打开链接"]}
                        url={row.content}
                      />
                    )}
                    <Action.CopyToClipboard
                      title={l[link ? "复制网址" : "复制提示词"]}
                      content={row.content}
                    />
                    {!link && (
                      <Action.Paste
                        title={l["粘贴提示词"]}
                        content={row.content}
                      />
                    )}
                    <Action
                      title={l["在 OpenMenu 中查看"]}
                      icon={Icon.Eye}
                      onAction={() => navigate("show/" + row.id)}
                    />
                    <LibraryActions labels={l} />
                  </ActionPanel>
                }
              />
            );
          })}
        </List.Section>
      )}
    </List>
  );
}
