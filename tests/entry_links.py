"""Run against the locally built server with an isolated database and browser."""
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile
import time

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]
TARGETS = {"projects": "dashboard", "kanban": "board", "todos": "backlog", "gantt": "gantt"}


def exercise(base, password):
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=os.environ.get("CHROMIUM_PATH"))
        page = browser.new_page()
        page.route("**/*", lambda route: route.continue_()
                   if route.request.url.startswith(base + "/") else route.abort())
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        calendar = page.request.get(base + "/calendar")
        assert calendar.status == 200 and "frame-ancestors 'none'" in calendar.headers["content-security-policy"]
        assert page.request.get(base + "/api/me/calendar").status == 401
        for key, view in TARGETS.items():
            for suffix in ("", "/"):
                url = base + "/apps/" + key + suffix
                response = page.request.get(url + "?start=admin", max_redirects=0)
                assert response.status == 302, (url, response.status)
                assert response.headers["location"] == "/?start=" + key
                page.goto(url)
                if key == "projects" and not suffix:
                    expect(page.locator("#login")).to_be_visible()
                    page.evaluate("localStorage.setItem('view','epics')")
                    page.fill("#l_name", "admin")
                    page.fill("#l_pw", password)
                    page.click("#l_go")
                expect(page.locator("#nav .active")).to_have_attribute("data-view", view)
                expect(page).to_have_url(base + "/")
        for query in ("?start=admin", "?start=gantt&start=projects", "?start=constructor"):
            page.goto(base + "/" + query)
            expect(page.locator("#nav .active")).to_have_attribute("data-view", "epics")
        feed = page.request.get(base + "/api/me/calendar")
        assert feed.status == 200 and "no-store" in feed.headers["cache-control"]
        assert "access-control-allow-origin" not in feed.headers
        assert feed.json() and all(set(row) == {"key", "title", "startDate", "dueDate"}
                                   for row in feed.json())
        assert not errors, errors
        browser.close()


def main():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    password = secrets.token_urlsafe(24)
    with tempfile.TemporaryDirectory() as work:
        env = {k: v for k, v in os.environ.items() if not k.startswith(("NEKO_", "JIRA_"))}
        env.update(NEKO_ADMIN_PASSWORD=password, NEKO_PORT=str(port), NEKO_BIND="127.0.0.1",
                   NEKO_PUBLIC=str(ROOT / "public"), NEKO_DB=str(Path(work) / "test.db"))
        server = subprocess.Popen([ROOT / "neko-projects"], cwd=work, env=env, stdout=subprocess.DEVNULL)
        try:
            for _ in range(150):
                if server.poll() is not None:
                    raise RuntimeError("Server exited during startup")
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=.2):
                        break
                except OSError:
                    time.sleep(.1)
            else:
                raise TimeoutError("Server did not start")
            exercise(f"http://127.0.0.1:{port}", password)
        finally:
            server.terminate()
            server.wait(timeout=10)


if __name__ == "__main__":
    main()
