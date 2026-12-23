import json
import os
import sys
import urllib.request

name, output = sys.argv[1:]
api = f"{os.environ['GITHUB_API_URL']}/repos/{os.environ['GITHUB_REPOSITORY']}/actions/artifacts?per_page=100&name={name}"
headers = {"Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}", "Accept": "application/vnd.github+json"}


class Redirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *arguments):
        request = super().redirect_request(*arguments)
        request.remove_header("Authorization")
        return request


with urllib.request.urlopen(urllib.request.Request(api, headers=headers)) as reply:
    found = [item for item in json.load(reply)["artifacts"] if not item["expired"]]
branch = os.environ["GITHUB_REF_NAME"]
found.sort(key=lambda item: (item["workflow_run"]["head_branch"] == branch, item["created_at"]), reverse=True)
if not found:
    print(f"no {name} yet")
    sys.exit(0)
print(f"{name} from run {found[0]['workflow_run']['id']} on {found[0]['workflow_run']['head_branch']}")
opener = urllib.request.build_opener(Redirect)
with opener.open(urllib.request.Request(found[0]["archive_download_url"], headers=headers)) as reply, open(output, "wb") as file:
    while chunk := reply.read(1 << 20):
        file.write(chunk)
