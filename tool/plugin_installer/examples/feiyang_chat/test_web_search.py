import json
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import web_search  # noqa: E402


class PlanSearchTest(unittest.TestCase):
    def setUp(self):
        self.cfg = dict(web_search.DEFAULT_CONFIG)

    def test_chitchat_is_not_searched(self):
        self.assertFalse(web_search.plan_search("你好", self.cfg)["should"])
        self.assertFalse(web_search.plan_search("你是谁？", self.cfg)["should"])
        self.assertFalse(web_search.plan_search("写一首诗", self.cfg)["should"])

    def test_factual_and_time_sensitive_are_searched(self):
        plan = web_search.plan_search("帮我搜索四川大学官网", self.cfg)
        self.assertTrue(plan["should"])
        self.assertEqual(plan["query"], "四川大学官网")
        self.assertTrue(web_search.plan_search("今天成都天气怎么样？", self.cfg)["should"])
        self.assertTrue(web_search.plan_search("Python 3.14 最新版本是什么", self.cfg)["should"])
        self.assertFalse(web_search.plan_search("把这段文字改得更简洁", self.cfg)["should"])

    def test_explicit_command_and_triggers(self):
        plan = web_search.plan_search("/search 四川大学 校训", self.cfg)
        self.assertEqual((plan["should"], plan["query"], plan["explicit"]), (True, "四川大学 校训", True))
        self.assertEqual(web_search.plan_search("搜索：成都天气", self.cfg)["query"], "成都天气")
        command_only = dict(self.cfg, trigger="command")
        self.assertFalse(web_search.plan_search("今天天气怎么样", command_only)["should"])
        self.assertTrue(web_search.plan_search("/search 天气", command_only)["should"])
        always = dict(self.cfg, trigger="always")
        self.assertEqual(web_search.plan_search("你好", always)["query"], "你好")
        disabled = dict(self.cfg, enabled=False)
        self.assertFalse(web_search.plan_search("今天天气怎么样", disabled)["should"])


class ParserTest(unittest.TestCase):
    def test_bing_parser(self):
        html = '''
        <ol id="b_results">
          <li class="b_algo"><h2><a href="https://www.scu.edu.cn/">四川大学 Sichuan University</a></h2>
            <div class="b_caption"><p>四川大学官方网站，提供学校新闻与招生信息。</p></div></li>
          <li class="b_algo"><h2><a href="https://www.bing.com/ck/a?u=a1aHR0cHM6Ly9leGFtcGxlLmNvbS9wYWdl&ntb=1">示例标题</a></h2>
            <p>示例摘要</p></li>
        </ol>'''
        results = web_search._parse_bing(html, 5)
        self.assertEqual(len(results), 2)
        self.assertEqual(results[0].title, "四川大学 Sichuan University")
        self.assertEqual(results[0].url, "https://www.scu.edu.cn/")
        self.assertIn("官方网站", results[0].snippet)
        self.assertEqual(results[1].url, "https://example.com/page")

    def test_ddg_parser_decodes_redirect(self):
        html = '''
        <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.com%2Fa">A 标题</a>
        <a class="result__snippet">A 摘要</a>
        <a rel="nofollow" class="result__a" href="https://example.org/b">B 标题</a>
        <a class="result__snippet">B 摘要</a>'''
        results = web_search._parse_ddg(html, 5)
        self.assertEqual(len(results), 2)
        self.assertEqual(results[0].url, "https://example.com/a")
        self.assertEqual(results[0].snippet, "A 摘要")
        self.assertEqual(results[1].url, "https://example.org/b")

    def test_context_and_sources_format(self):
        results = [
            web_search.SearchResult(title="标题一", url="https://example.com/1", snippet="摘要一", content="正文一"),
            web_search.SearchResult(title="标题二", url="https://example.com/2", snippet="摘要二"),
        ]
        context = web_search.format_context("测试查询", "bing", results)
        self.assertIn("搜索词：测试查询", context)
        self.assertIn("[1] 标题一", context)
        self.assertIn("URL: https://example.com/1", context)
        self.assertIn("摘要一", context)
        self.assertIn("正文一", context)
        self.assertIn("不要编造", context)
        sources = web_search.format_sources("测试查询", "bing", results)
        self.assertIn("联网搜索：测试查询（bing）", sources)
        self.assertIn("[2] 标题二 — https://example.com/2", sources)

    def test_private_and_loopback_urls_are_rejected(self):
        for url in ("http://127.0.0.1:8787/health", "http://localhost/a", "http://10.0.0.1/x", "http://192.168.1.1/", "file:///C:/Windows/win.ini"):
            with self.assertRaises(web_search.SearchError, msg=url):
                web_search._validate_public_url(url)

    def test_context_respects_char_budget(self):
        results = [
            web_search.SearchResult(title="很长的标题" * 20, url="https://example.com/" + "a" * 200, snippet="摘要" * 200, content="正文" * 400)
            for _ in range(5)
        ]
        context = web_search.format_context("测试查询", "bing", results, max_chars=600)
        self.assertLessEqual(len(context), 600)
        self.assertIn("【联网搜索资料】", context)


class SearchFlowTest(unittest.TestCase):
    def test_search_for_chat_with_stubbed_provider(self):
        original = web_search.PROVIDERS["bing"]
        calls = []

        def fake(query, cfg):
            calls.append(query)
            return [web_search.SearchResult(title="结果", url="https://example.com/", snippet="摘要")]

        web_search.PROVIDERS["bing"] = fake
        try:
            cfg = dict(web_search.DEFAULT_CONFIG, fetch_pages=0)
            outcome = web_search.search_for_chat("帮我搜索四川大学官网", cfg=cfg)
            self.assertTrue(outcome["searched"])
            self.assertEqual(outcome["query"], "四川大学官网")
            self.assertEqual(outcome["provider"], "bing")
            self.assertEqual(calls, ["四川大学官网"])
            self.assertEqual(len(outcome["results"]), 1)
            self.assertIn("四川大学官网", outcome["sources"])
            no_search = web_search.search_for_chat("你好", cfg=cfg)
            self.assertFalse(no_search["searched"])
            self.assertEqual(calls, ["四川大学官网"])

            def fail(query, cfg):
                raise web_search.SearchError("模拟断网")

            web_search.PROVIDERS["bing"] = fail
            failed = web_search.search_for_chat("今天有什么新闻？", cfg=cfg)
            self.assertFalse(failed["searched"])
            self.assertIn("模拟断网", failed["error"])
        finally:
            web_search.PROVIDERS["bing"] = original

    def test_env_overrides(self):
        old = os.environ.copy()
        try:
            os.environ.update({
                "FEIYANG_SEARCH_ENABLED": "0",
                "FEIYANG_SEARCH_TRIGGER": "always",
                "FEIYANG_SEARCH_COUNT": "3",
            })
            cfg = web_search.load_config()
            self.assertFalse(cfg["enabled"])
            self.assertEqual(cfg["trigger"], "always")
            self.assertEqual(cfg["max_results"], 3)
        finally:
            os.environ.clear()
            os.environ.update(old)


    def test_weather_vertical_uses_open_meteo_direct_answer(self):
        geo = json.dumps({"results": [{"name": "成都", "admin1": "四川", "latitude": 30.66667, "longitude": 104.06667}]})
        forecast = json.dumps({
            "timezone": "Asia/Shanghai",
            "current": {"time": "2026-12-22T01:30", "temperature_2m": 3.4, "apparent_temperature": 0.6, "relative_humidity_2m": 82, "weather_code": 1, "wind_speed_10m": 5.2},
            "daily": {"weather_code": [3, 61, 3], "temperature_2m_max": [8.6, 10.0, 9.0], "temperature_2m_min": [1.0, 2.0, 1.5], "precipitation_probability_max": [0, 30, 10]},
        })
        cfg = dict(web_search.DEFAULT_CONFIG)
        with mock.patch.object(web_search, "_http_open", return_value=object()), mock.patch.object(web_search, "_read_text", side_effect=[geo, forecast]):
            out = web_search._weather_lookup("成都今天天气怎么样", cfg)
        self.assertTrue(out["searched"])
        self.assertEqual(out["provider"], "open-meteo")
        self.assertIn("3.4°C", out["direct_answer"])
        self.assertIn("今天：1~9°C", out["direct_answer"])
        self.assertIn("大致晴朗", out["direct_answer"])
        self.assertIn("Open-Meteo", out["sources"])

        with mock.patch.object(web_search, "_http_open", return_value=object()), mock.patch.object(web_search, "_read_text", side_effect=[geo, forecast]):
            tomorrow = web_search._weather_lookup("明天成都会下雨吗", cfg)
        self.assertIn("明天：2~10°C", tomorrow["direct_answer"])
        self.assertIn("小雨", tomorrow["direct_answer"])

        no_city = web_search._weather_lookup("今天天气怎么样", cfg)
        self.assertFalse(no_city["searched"])
        self.assertEqual(no_city["reason"], "need_city")
        self.assertIn("城市", no_city["direct_answer"])
        with_city = web_search._weather_lookup("今天天气怎么样", dict(cfg, default_city="成都"))
        self.assertTrue(with_city["searched"])
        self.assertIn("成都", with_city["direct_answer"])


if __name__ == "__main__":
    unittest.main()
