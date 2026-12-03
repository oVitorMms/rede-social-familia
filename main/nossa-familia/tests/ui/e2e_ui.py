"""
Testes de interface (Etapa 3) — navegação, responsividade, modais, toasts,
modo escuro, movimento reduzido, CSP e erros de console.

Como rodar (opcional; exige Python e Playwright):
    pip install playwright pytest-playwright pillow
    playwright install chromium
    # em um terminal, na raiz do projeto:
    python3 -m http.server 8765
    # em outro terminal:
    python3 tests/ui/e2e_ui.py

Variáveis opcionais:
    APP_URL         endereço do index.html (padrão http://127.0.0.1:8765/index.html)
    SHOTS_DIR       pasta para salvar capturas de tela (padrão tests/ui/screenshots)

O app roda COM a Content-Security-Policy ligada: qualquer script/estilo
bloqueado aparece como erro de console e reprova o teste.
"""
import os
import pathlib
import asyncio
from playwright.async_api import async_playwright, expect

BASE = os.environ.get("APP_URL", "http://127.0.0.1:8765/index.html")
ROOT = pathlib.Path(__file__).resolve().parents[2]
SHOTS = pathlib.Path(os.environ.get("SHOTS_DIR", ROOT / "tests" / "ui" / "screenshots"))
SHOTS.mkdir(parents=True, exist_ok=True)
results = []
def check(label, ok, extra=""):
    results.append((label, bool(ok), extra))

async def run():
    async with async_playwright() as p:
        browser = await p.chromium.launch()
        for name, viewport in [("mobile", {"width": 390, "height": 844}), ("desktop", {"width": 1280, "height": 800})]:
            ctx = await browser.new_context(viewport=viewport, device_scale_factor=1)
            page = await ctx.new_page()
            errors, failed = [], []
            page.on("console", lambda m, e=errors: e.append(m.text) if m.type in ("error",) else None)
            page.on("pageerror", lambda ex, e=errors: e.append(str(ex)))
            page.on("requestfailed", lambda r, f=failed: f.append(r.url))

            await page.goto(BASE)
            await page.wait_for_selector("#view h1")
            check(f"[{name}] carrega e redireciona para #/inicio", page.url.endswith("#/inicio"), page.url)
            check(f"[{name}] título da página", "Início" in await page.title(), await page.title())

            # navegação visível correta por breakpoint
            sidebar_visible = await page.locator("#sidebar").is_visible()
            bottom_visible = await page.locator("#bottom-nav").is_visible()
            topbar_visible = await page.locator("#topbar").is_visible()
            if name == "mobile":
                check("[mobile] bottom nav visível, sidebar oculta", bottom_visible and topbar_visible and not sidebar_visible)
            else:
                check("[desktop] sidebar visível, bottom nav oculta", sidebar_visible and not bottom_visible and not topbar_visible)

            nav_sel = "#bottom-nav" if name == "mobile" else "#sidebar"
            links = nav_sel + " [data-nav-key]"
            check(f"[{name}] 5 itens de navegação", await page.locator(links).count() == 5)
            active = await page.locator(f"{links}[aria-current=page]").get_attribute("data-nav-key")
            check(f"[{name}] item ativo = inicio", active == "inicio", str(active))

            # clicar em cada item e verificar rota/ativo/foco
            for key, path in [("familia", "/familia/membros"), ("calendario", "/calendario"), ("filmes", "/filmes/rodada"), ("perfil", "/perfil"), ("inicio", "/inicio")]:
                await page.locator(f"{links}[data-nav-key={key}]").click()
                await page.wait_for_url(f"**/index.html#{path}")
                try:
                    await expect(page.locator(f"{links}[data-nav-key={key}]")).to_have_attribute("aria-current", "page", timeout=3000)
                    ok, act = True, key
                except AssertionError:
                    ok, act = False, await page.locator(f"{links}[aria-current=page]").get_attribute("data-nav-key")
                check(f"[{name}] clique em {key} → {path} e destaca", ok, str(act))
            try:
                await expect(page.locator("#view h1")).to_be_focused(timeout=3000)
                focused = "H1"
            except AssertionError:
                focused = await page.evaluate("document.activeElement && document.activeElement.tagName")
            check(f"[{name}] foco move para o H1 após navegar", focused == "H1", focused)

            # sub-navegação da Família
            await page.goto(BASE + "#/familia/pets")
            await page.wait_for_selector(".subnav")
            cur = await page.locator(".subnav [aria-current=page]").inner_text()
            check(f"[{name}] subnav Família destaca Pets", cur == "Pets", cur)
            await page.locator(".subnav >> text=Boletim").click()
            await page.wait_for_url("**/index.html#/familia/boletim")
            check(f"[{name}] subnav leva a /familia/boletim", True)

            # redirects e 404
            await page.goto(BASE + "#/filmes")
            await page.wait_for_url("**/index.html#/filmes/rodada")
            check(f"[{name}] #/filmes redireciona para /filmes/rodada", True)
            await page.goto(BASE + "#/nao-existe")
            await page.wait_for_selector("text=Não achamos essa página")
            check(f"[{name}] rota inexistente mostra 404 interno", True)

            # reload em rota profunda (comportamento do GitHub Pages)
            await page.goto(BASE + "#/familia/profissionais")
            await page.reload()
            await page.wait_for_selector(".subnav")
            check(f"[{name}] recarregar rota profunda funciona", await page.locator(".state").count() == 1)

            # botão voltar
            await page.goto(BASE + "#/inicio")
            await page.wait_for_selector("#view h1")
            await page.goto(BASE + "#/calendario")
            await expect(page.locator('#view h1')).to_have_text('Calendário')
            await page.go_back()
            await page.wait_for_url("**/index.html#/inicio")
            await expect(page.locator('#view h1')).to_have_text('Início')
            check(f"[{name}] botão Voltar restaura a tela anterior", True)

            # galeria: toast, modal, confirmação, loading
            await page.goto(BASE + "#/componentes")
            await page.wait_for_selector(".gallery-section")
            await page.get_by_role("button", name="Toast de sucesso").click()
            await page.wait_for_selector(".toast--success")
            check(f"[{name}] toast de sucesso aparece", True)
            await page.get_by_role("button", name="Toast de erro").click()
            role = await page.locator(".toast--error").get_attribute("role")
            check(f"[{name}] toast de erro usa role=alert", role == "alert", role)
            for _ in range(5):
                await page.get_by_role("button", name="Toast informativo").click()
            n = await page.locator(".toast:not(.is-leaving)").count()
            check(f"[{name}] no máximo 3 toasts visíveis / sem duplicar", n <= 3, str(n))
            await page.screenshot(path=str(SHOTS / f"{name}-gallery-top.png"))

            opener = page.get_by_role("button", name="Janela simples")
            await opener.click()
            await page.wait_for_selector("dialog[open]")
            check(f"[{name}] modal abre (dialog nativo)", True)
            await page.keyboard.press("Escape")
            await page.wait_for_selector("dialog[open]", state="detached")
            check(f"[{name}] Esc fecha o modal", True)
            back_focus = await page.evaluate("document.activeElement?.textContent")
            check(f"[{name}] foco volta ao botão que abriu", back_focus and "Janela simples" in back_focus, str(back_focus))
            locked = page.get_by_role("button", name="Janela obrigatória")
            await locked.click()
            await page.wait_for_selector("dialog[open]")
            await page.keyboard.press("Escape")
            await page.wait_for_timeout(300)
            check(f"[{name}] modal obrigatório NÃO fecha com Esc", await page.locator("dialog[open]").count() == 1)
            await page.get_by_role("button", name="Continuar").click()
            await page.wait_for_selector("dialog[open]", state="detached")

            await page.get_by_role("button", name="Confirmar exclusão").click()
            await page.wait_for_selector("dialog[open]")
            focus_txt = await page.evaluate("document.activeElement?.textContent")
            check(f"[{name}] confirmação foca 'Cancelar' (caminho seguro)", focus_txt == "Cancelar", str(focus_txt))
            await page.get_by_role("button", name="Excluir", exact=True).click()
            await page.wait_for_selector("dialog[open]", state="detached")
            res = await page.locator("p[role=status]").first.inner_text()
            check(f"[{name}] confirmação devolve true", "confirmou" in res, res)

            # modal com formulário: validação e onClick assíncrono
            await page.get_by_role("button", name="Janela com formulário").click()
            await page.wait_for_selector("dialog[open]")
            await page.screenshot(path=str(SHOTS / f"{name}-modal-form.png"))
            await page.locator("dialog").get_by_role("button", name="Salvar", exact=True).click()
            await page.wait_for_selector("dialog[open]")
            check(f"[{name}] modal não fecha com campo inválido (onClick → false)", True)
            # o toast "Informe um nome." deve estar VISÍVEL (acima do fundo escurecido) e sem cobrir os botões do modal
            toast_loc = page.locator(".toast--error", has_text="Informe um nome")
            await expect(toast_loc).to_be_visible()
            await page.wait_for_timeout(450)  # fim da animação de entrada
            box = await toast_loc.bounding_box()
            png = await page.screenshot(clip={"x": box["x"] + 60, "y": box["y"] + 8, "width": 40, "height": 10})
            from PIL import Image; import io
            px = Image.open(io.BytesIO(png)).convert("RGB").getpixel((20, 5))
            bright = min(px) >= 240   # superfície branca do toast; se estivesse sob o backdrop, seria bem mais escura
            check(f"[{name}] toast de erro aparece ACIMA do fundo do modal", bright, str(px))
            overlap = False
            for btn in await page.locator("dialog .modal__footer button").all():
                bb = await btn.bounding_box()
                if bb and not (box["x"] + box["width"] <= bb["x"] or bb["x"] + bb["width"] <= box["x"] or box["y"] + box["height"] <= bb["y"] or bb["y"] + bb["height"] <= box["y"]):
                    overlap = True
            check(f"[{name}] toast NÃO cobre os botões do modal", not overlap)
            await page.fill("#sheet-name", "Churrasco")
            await page.locator("dialog").get_by_role("button", name="Salvar", exact=True).click()
            await page.wait_for_selector("dialog[open]", state="detached", timeout=4000)
            check(f"[{name}] modal fecha após salvar assíncrono", True)

            # botão busy
            btn = page.locator("#view").get_by_role("button", name="Salvar", exact=True)
            await btn.click()
            busy = await btn.get_attribute("aria-busy")
            dis = await btn.is_disabled()
            check(f"[{name}] botão ocupado: aria-busy + desabilitado", busy == "true" and dis)
            await expect(page.locator('.btn[aria-busy=true]')).to_have_count(0, timeout=4000)

            # validação de campo
            await page.fill("#demo-email", "invalido")
            await page.locator("#demo-email").blur()
            err = await page.locator("#demo-email-feedback").inner_text()
            check(f"[{name}] validação de e-mail mostra erro", "válido" in err, err)

            # sem rolagem horizontal
            overflow = await page.evaluate("document.documentElement.scrollWidth > document.documentElement.clientWidth")
            check(f"[{name}] galeria sem rolagem horizontal", not overflow)

            # screenshots das telas principais
            for slug, path in [("inicio", "/inicio"), ("familia", "/familia/membros"), ("filmes", "/filmes/rodada")]:
                await page.goto(BASE + "#" + path)
                await page.wait_for_selector("#view .state")
                ov = await page.evaluate("document.documentElement.scrollWidth > document.documentElement.clientWidth")
                check(f"[{name}] {slug} sem rolagem horizontal", not ov)
                await page.screenshot(path=str(SHOTS / f"{name}-{slug}.png"))

            # offline banner
            await ctx.set_offline(True)
            await page.evaluate("window.dispatchEvent(new Event('offline'))")
            vis = await page.locator(".connection-banner").is_visible()
            check(f"[{name}] banner offline aparece", vis)
            await ctx.set_offline(False)
            await page.evaluate("window.dispatchEvent(new Event('online'))")
            await page.wait_for_selector(".toast--success >> text=Conexão restabelecida")
            check(f"[{name}] banner some e avisa ao voltar online", not await page.locator(".connection-banner").is_visible())

            check(f"[{name}] sem erros no console", not errors, "; ".join(errors)[:300])
            check(f"[{name}] sem requisições falhas", not failed, "; ".join(failed)[:300])
            await ctx.close()

        # modo escuro + movimento reduzido
        ctx = await browser.new_context(viewport={"width": 390, "height": 844}, color_scheme="dark", reduced_motion="reduce")
        page = await ctx.new_page()
        await page.goto(BASE + "#/componentes")
        await page.wait_for_selector(".gallery-section")
        bg = await page.evaluate("getComputedStyle(document.body).backgroundColor")
        check("[dark] fundo escuro aplicado", bg == "rgb(28, 23, 19)", bg)
        await page.screenshot(path=str(SHOTS / "mobile-dark-gallery.png"))
        await page.get_by_role("button", name="Janela simples").click()
        await page.wait_for_selector("dialog[open]")
        await page.keyboard.press("Escape")
        await page.wait_for_selector("dialog[open]", state="detached", timeout=1000)
        check("[reduced-motion] modal fecha sem esperar animação", True)
        await ctx.close()

        # previewMode desligado → aviso de auth pendente
        ctx = await browser.new_context(viewport={"width": 390, "height": 844})
        page = await ctx.new_page()
        async def fulfill(route):
            body = open(ROOT / "js" / "config.js", encoding="utf-8").read().replace("previewMode: true", "previewMode: false")
            await route.fulfill(status=200, content_type="text/javascript", body=body)
        await page.route("**/js/config.js", fulfill)
        await page.goto(BASE)
        await page.wait_for_selector("text=Login ainda não disponível")
        check("[guarda] previewMode=false mostra aviso de login pendente", True)
        await ctx.close()
        await browser.close()

asyncio.run(run())
fails = [r for r in results if not r[1]]
for label, ok, extra in results:
    print(("PASS " if ok else "FAIL ") + label + (f"  [{extra}]" if (extra and not ok) else ""))
print(f"\n{len(results)-len(fails)}/{len(results)} verificações passaram")
