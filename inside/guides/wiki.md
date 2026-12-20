# Setting up the wiki

These guides live in this repo, in `guides/`, so they're reviewed in merge requests and
change together with the tools. The project's GitLab wiki shows the same pages for people
who'd rather browse. `guides/wiki.sh` copies them over; the repo is the source, so edit
here, never in the wiki.

## Once: turn the wiki on (a maintainer)

1. In the project: **Settings > General > Visibility, project features, permissions**.
   Turn **Wiki** on, at least for project members, and **Save changes**.
2. **Plan > Wiki > Create your first page**. Leave the title `home`, type anything, and
   save. That creates the wiki's git repository; the first sync replaces the page.

Pushing to the wiki needs the Developer role in the project.

## Copy the guides over

From the twentyy clone on WSL (pods have no clone):

```sh
cd ~/twentyy && git pull
guides/wiki.sh -n      # what would change
guides/wiki.sh
```

It clones `<this project>.wiki.git` with the same login git already uses here,
writes `README.md` as `home` and each guide as its own page (its `# ` heading becomes the
page title), and pushes. Pages you made
in the wiki by hand stay. A guide deleted from `guides/` stays in the wiki until someone
deletes the page there.

Run it after a merge request that changes `guides/`, or let CI do it (below).

## Optional: CI keeps it in sync

1. **Settings > Access tokens > Add new token**: name `wiki-sync`, role **Developer**, scope
   **write_repository**, an expiry date you'll remember.
2. **Settings > CI/CD > Variables > Add variable**: key `WIKI_TOKEN`, the token as the
   value, **Masked**, **Protected**.
3. Add this job to `.gitlab-ci.yml` (and `wiki` to its `stages`). Its image needs bash, git
   and sed; set `WIKI_JOB_IMAGE` beside `JOB_IMAGE`.

```yaml
wiki:
  stage: wiki
  image: $WIKI_JOB_IMAGE
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $WIKI_TOKEN
      changes: [guides/**/*]
  variables:
    GIT_DEPTH: "1"
  script:
    - WIKI_URL="https://wiki-sync:${WIKI_TOKEN}@${CI_SERVER_FQDN}/${CI_PROJECT_PATH}.wiki.git" bash guides/wiki.sh
```

`CI_SERVER_FQDN` needs GitLab 16.10 or newer; on an older one use `CI_SERVER_HOST`
(and `:${CI_SERVER_PORT}` if GitLab isn't on 443). The job token CI gives every job can't
push to a wiki, which is why it needs its own.

## Writing a guide

- One topic per file, `lowercase-with-hyphens.md`. The file name becomes the page's address
  and its title. Add it to the list in `README.md`.
- Link other guides as `[podman](podman.md)`. The sync turns that into a wiki link. Don't
  link outside `guides/`: those links break in the wiki.
- Short: the facts someone needs to do it, then the gotchas. Commands people can paste.
- Everything here must work offline. No links to the internet; the people reading this
  can't open them.
- `glow guides/` reads them in the terminal, on WSL and in a pod
  (`/opt/twentyy/repo/guides`).
