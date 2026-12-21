"""Unit tests for notice_log.append_notice using fictional weather alerts."""

import unittest

from notice_log import append_notice


class TestAppendNotice(unittest.TestCase):
    def test_append_normal_notice_to_empty_list(self) -> None:
        new_items, added = append_notice(
            [], "阵雨提醒", "午后云层增厚，出门请带伞"
        )
        self.assertTrue(added)
        self.assertEqual(
            new_items,
            [{"title": "阵雨提醒", "body": "午后云层增厚，出门请带伞"}],
        )

    def test_strip_whitespace_for_new_text_and_request_id(self) -> None:
        new_items, added = append_notice(
            [],
            "  \t大风预警\n ",
            "\n阵风可达七级  ",
            request_id="  wx-wind-01\t ",
        )
        self.assertTrue(added)
        self.assertEqual(
            new_items,
            [
                {
                    "title": "大风预警",
                    "body": "阵风可达七级",
                    "request_id": "wx-wind-01",
                }
            ],
        )

    def test_skip_duplicate_normal_notice_when_last_matches(self) -> None:
        items = [{"title": "降温提醒", "body": "明晨气温降至4度"}]
        new_items, added = append_notice(
            items, " 降温提醒 ", "\t明晨气温降至4度\n"
        )
        self.assertFalse(added)
        self.assertEqual(new_items, items)
        self.assertIsNot(new_items, items)
        self.assertIsNot(new_items[0], items[0])

    def test_normal_notice_added_when_matching_entry_is_not_last(self) -> None:
        items = [
            {"title": "阵雨提醒", "body": "请带伞"},
            {"title": "转晴提醒", "body": "傍晚逐渐放晴"},
        ]
        new_items, added = append_notice(items, "阵雨提醒", "请带伞")
        self.assertTrue(added)
        self.assertEqual(len(new_items), 3)
        self.assertEqual(new_items[-1], {"title": "阵雨提醒", "body": "请带伞"})

    def test_normal_notice_added_when_title_or_body_differs(self) -> None:
        items = [{"title": "阵雨提醒", "body": "上午小雨"}]

        by_body, added_body = append_notice(items, "阵雨提醒", "下午中雨")
        self.assertTrue(added_body)
        self.assertEqual(len(by_body), 2)
        self.assertEqual(by_body[-1], {"title": "阵雨提醒", "body": "下午中雨"})

        by_title, added_title = append_notice(items, "雷雨提醒", "上午小雨")
        self.assertTrue(added_title)
        self.assertEqual(len(by_title), 2)
        self.assertEqual(by_title[-1], {"title": "雷雨提醒", "body": "上午小雨"})

    def test_normal_notice_added_when_last_has_request_id(self) -> None:
        items = [
            {
                "title": "暴雨预警",
                "body": "低洼路段注意积水",
                "request_id": "wx-rain-1",
            }
        ]
        new_items, added = append_notice(items, "暴雨预警", "低洼路段注意积水")
        self.assertTrue(added)
        self.assertEqual(len(new_items), 2)
        self.assertEqual(
            new_items[-1], {"title": "暴雨预警", "body": "低洼路段注意积水"}
        )
        self.assertNotIn("request_id", new_items[-1])

    def test_request_id_notice_added_even_when_last_normal_matches(self) -> None:
        items = [{"title": "高温提醒", "body": "午后注意防晒"}]
        new_items, added = append_notice(
            items, "高温提醒", "午后注意防晒", request_id="wx-heat-1"
        )
        self.assertTrue(added)
        self.assertEqual(len(new_items), 2)
        self.assertEqual(
            new_items[-1],
            {
                "title": "高温提醒",
                "body": "午后注意防晒",
                "request_id": "wx-heat-1",
            },
        )

    def test_request_id_deduplicates_anywhere_even_if_text_changes(self) -> None:
        items = [
            {
                "title": "台风初报",
                "body": "中心距海岸300公里",
                "request_id": "wx-typhoon-1",
            },
            {"title": "海风增强", "body": "沿海阵风八级"},
        ]
        new_items, added = append_notice(
            items,
            "台风路径修订",
            "中心距海岸220公里",
            request_id="  wx-typhoon-1 ",
        )
        self.assertFalse(added)
        self.assertEqual(new_items, items)
        self.assertEqual(new_items[0]["title"], "台风初报")

    def test_different_request_id_added_with_identical_content(self) -> None:
        items = [
            {
                "title": "霜冻预警",
                "body": "夜间地表温度低于零度",
                "request_id": "wx-frost-1",
            }
        ]
        new_items, added = append_notice(
            items,
            "霜冻预警",
            "夜间地表温度低于零度",
            request_id="wx-frost-2",
        )
        self.assertTrue(added)
        self.assertEqual(len(new_items), 2)
        self.assertEqual(new_items[1]["request_id"], "wx-frost-2")

    def test_default_limit_twelve_keeps_latest_entries(self) -> None:
        items = [
            {"title": f"天气播报{i}", "body": f"第{i}小时预报"}
            for i in range(1, 13)
        ]
        new_items, added = append_notice(items, "天气播报13", "第13小时预报")
        self.assertTrue(added)
        self.assertEqual(len(new_items), 12)
        self.assertEqual(new_items[0]["title"], "天气播报2")
        self.assertEqual(new_items[-1]["title"], "天气播报13")

    def test_limit_one_boundary(self) -> None:
        first_items, first_added = append_notice(
            [], "晨雾提醒", "能见度不足500米", limit=1
        )
        self.assertTrue(first_added)
        self.assertEqual(len(first_items), 1)

        second_items, second_added = append_notice(
            first_items, "雾散转晴", "上午十时能见度恢复", limit=1
        )
        self.assertTrue(second_added)
        self.assertEqual(
            second_items,
            [{"title": "雾散转晴", "body": "上午十时能见度恢复"}],
        )

    def test_add_truncates_when_existing_exceeds_limit(self) -> None:
        items = [
            {"title": "播报1", "body": "多云"},
            {"title": "播报2", "body": "阴天"},
            {"title": "播报3", "body": "小雨"},
            {"title": "播报4", "body": "中雨"},
        ]
        new_items, added = append_notice(items, "播报5", "大雨", limit=2)
        self.assertTrue(added)
        self.assertEqual(
            new_items,
            [
                {"title": "播报4", "body": "中雨"},
                {"title": "播报5", "body": "大雨"},
            ],
        )

    def test_skip_preserves_order_and_count_when_exceeding_limit(self) -> None:
        items = [
            {"title": "寒潮预报", "body": "冷空气南下", "request_id": "wx-cold-1"},
            {"title": "大风提醒", "body": "北风五级"},
            {"title": "降温提醒", "body": "体感偏冷"},
            {"title": "小雪提醒", "body": "路面湿滑"},
        ]

        dup_normal, added_normal = append_notice(
            items, "小雪提醒", "路面湿滑", limit=2
        )
        self.assertFalse(added_normal)
        self.assertEqual(len(dup_normal), 4)
        self.assertEqual(dup_normal, items)

        dup_id, added_id = append_notice(
            items, "寒潮更新", "降温幅度加大", request_id="wx-cold-1", limit=2
        )
        self.assertFalse(added_id)
        self.assertEqual(len(dup_id), 4)
        self.assertEqual(dup_id, items)

    def test_does_not_mutate_or_share_input_on_add_and_skip(self) -> None:
        items = [
            {"title": "雾霾提醒", "body": "外出佩戴口罩", "request_id": "wx-aqi-1"},
            {"title": "干燥提醒", "body": "室内注意加湿"},
        ]
        snapshot = [dict(item) for item in items]

        added_items, added = append_notice(items, "微风提醒", "空气质量转良")
        self.assertTrue(added)
        self.assertEqual(items, snapshot)
        self.assertIsNot(added_items, items)
        for out_item in added_items:
            for in_item in items:
                self.assertIsNot(out_item, in_item)
        added_items[0]["title"] = "已修改"
        added_items.append({"title": "额外", "body": "测试"})
        self.assertEqual(items, snapshot)

        skipped_items, skipped_added = append_notice(
            items, "干燥提醒", "室内注意加湿"
        )
        self.assertFalse(skipped_added)
        self.assertEqual(items, snapshot)
        self.assertIsNot(skipped_items, items)
        for out_item, in_item in zip(skipped_items, items):
            self.assertIsNot(out_item, in_item)
        skipped_items[1]["body"] = "被改动"
        self.assertEqual(items, snapshot)

    def test_invalid_items_container(self) -> None:
        for bad_items in (None, (), {}, "weather", 123, True):
            with self.subTest(bad_items=bad_items):
                with self.assertRaises(ValueError):
                    append_notice(bad_items, "晴天提醒", "适合晾晒")  # type: ignore[arg-type]

    def test_invalid_records_in_items(self) -> None:
        bad_item_lists = [
            ["not-a-dict"],
            [None],
            [{"title": "只有标题"}],
            [{"body": "只有正文"}],
            [{"title": "雾霾", "body": "戴口罩", "level": "yellow"}],
            [{"title": "雾霾", "body": "戴口罩", 1: "extra"}],
            [{"title": "", "body": "正文"}],
            [{"title": "   ", "body": "正文"}],
            [{"title": None, "body": "正文"}],
            [{"title": "标题", "body": ""}],
            [{"title": "标题", "body": "\t\n "}],
            [{"title": "标题", "body": 123}],
            [{"title": "标题", "body": "正文", "request_id": ""}],
            [{"title": "标题", "body": "正文", "request_id": "  \t "}],
            [{"title": "标题", "body": "正文", "request_id": None}],
            [{"title": "标题", "body": "正文", "request_id": 42}],
            [{"title": "标题", "body": "正文", "request_id": False}],
            [
                {"title": "", "body": "无效旧记录"},
                {"title": "有效记录", "body": "小雨"},
            ],
        ]
        for bad_items in bad_item_lists:
            with self.subTest(bad_items=bad_items):
                with self.assertRaises(ValueError):
                    append_notice(bad_items, "天气提醒", "天气转晴", limit=1)  # type: ignore[arg-type]

    def test_invalid_limit(self) -> None:
        for bad_limit in (0, -1, -10, True, False, 1.0, 2.5, "12", None):
            with self.subTest(bad_limit=bad_limit):
                with self.assertRaises(ValueError):
                    append_notice([], "晴朗提醒", "昼夜温差大", limit=bad_limit)  # type: ignore[arg-type]

    def test_invalid_new_title_body_and_request_id(self) -> None:
        for bad_title in ("", "  \t\n ", None, 100, ["雨"]):
            with self.subTest(bad_title=bad_title):
                with self.assertRaises(ValueError):
                    append_notice([], bad_title, "午后有雨")  # type: ignore[arg-type]

        for bad_body in ("", "   ", None, 200):
            with self.subTest(bad_body=bad_body):
                with self.assertRaises(ValueError):
                    append_notice([], "降雨提醒", bad_body)  # type: ignore[arg-type]

        for bad_id in ("", "  \n ", 300, True, False):
            with self.subTest(bad_id=bad_id):
                with self.assertRaises(ValueError):
                    append_notice([], "降雨提醒", "午后有雨", request_id=bad_id)  # type: ignore[arg-type]


if __name__ == "__main__":
    unittest.main()
