"""Scripted UI states, capture events, voice cues, and withheld answers."""


def cue(time, text):
    return time, text


def page(time, title, view="table", **options):
    return {"t": time, "page": title, "view": view, **options}


def circle(start, x, y, rx, ry, color="#718aff"):
    import math
    return start, color, [
        (round(x + rx * math.cos(i * math.tau / 32)), round(y + ry * math.sin(i * math.tau / 32)))
        for i in range(33)
    ]


def line(start, color, *points):
    return start, color, points


def fixture(duration, pages, voice, pointer, questions, *, drawings=(), clicks=(), keys=(), scroll=()):
    return dict(duration=duration, pages=pages, voice=voice, pointer=pointer, questions=questions,
                drawings=drawings, clicks=clicks, keys=keys, scroll=scroll)


SCENARIOS = {
    "pointed-button": fixture(
        8, [page(0, "Outbound rules", "buttons")],
        [cue(2.0, "Could you make this button bigger? It's hard to hit.")],
        [(0, 1051, 325), (1.4, 1514, 248), (5.7, 1568, 248), (8, 1618, 301)],
        [
            ("What does the user want done?", "Make the Test delivery button larger or easier to hit."),
            ("Which button is circled?", "Test delivery."),
            ("Which labeled button is immediately to its right?", "Save rule."),
            ("What page is open?", "Outbound rules."),
        ],
        drawings=[circle(1.6, 1550, 246, 68, 26)],
    ),
    "misplaced-menu": fixture(
        20, [page(0, "Shipment queue"), page(6.3, "Shipment queue", menu=(523, 570)),
             page(15.0, "Shipment queue")],
        [cue(1, "Watch what happens when I use the little button on this row."),
         cue(7.0, "See? The menu opens way over there. Anchor it to the button I clicked."),
         cue(15.7, "Opening and dismissing it otherwise seems fine.")],
        [(0, 1057, 500), (5.9, 1791, 542), (6.3, 1791, 542), (10, 635, 600),
         (13.0, 655, 644), (16.5, 935, 453), (20, 1365, 429)],
        [
            ("What does the user want done?", "Anchor the row action menu to the row ellipsis that was clicked; currently it opens far to the left."),
            ("Which row's action button is clicked?", "Fern Paper, shipment SH-1046."),
            ("Where does the menu open relative to the clicked button?", "Far to the left and slightly below."),
            ("What is the last menu item?", "Print packing slip."),
        ], clicks=[(6.3, 1791, 542)], keys=[(15.0, "Escape")],
    ),
    "sidebar-flash": fixture(
        30, [page(0, "Shipment queue"), page(12.27, "Shipment queue", collapsed=True),
             page(12.57, "Shipment queue"), page(13.2, "Shipment queue", filter_name="In transit")],
        [cue(1.0, "There's a little glitch in the transition here. Let me show you."),
         cue(9, "Watch the layout as I change the filter."),
         cue(13.7, "Did you catch that? Can you make the transition steady?"),
         cue(22, "It only happens during the switch. The settled page is fine.")],
        [(0, 1307, 389), (8.0, 1546, 386), (12.1, 1610, 363), (12.27, 1610, 363),
         (19.0, 1490, 563), (30, 1430, 638)],
        [
            ("What does the user want done?", "Keep the left sidebar and content stable when switching to the In transit filter; eliminate the brief sidebar collapse and content jump."),
            ("What moves during the glitch?", "The left navigation briefly shrinks to an icon rail and the table shifts left, then both snap back."),
            ("Which filter is selected after the switch?", "In transit."),
            ("Approximately when does the sidebar glitch occur?", "From 12.27 to 12.57 seconds, about 0.30 seconds."),
        ], clicks=[(12.27, 1610, 363)],
    ),
    "trace-line": fixture(
        15, [page(0, "Worker terminal", "terminal")],
        [cue(1.1, "The batch dies after it starts exporting."),
         cue(5.2, "This is the error I mean. Can you fix whatever is producing it?")],
        [(0, 546, 425), (4.8, 235, 612), (7.8, 810, 654), (15, 802, 711)],
        [
            ("What does the user want done?", "Fix the export failure identified by the underlined ValueError concerning warehouse code EU-17."),
            ("What is the exact line the user underlines?", "ValueError: unknown warehouse code 'EU-17' in returns_export"),
            ("Which command started the export?", "python -m jobs.export_returns --region eu --batch B-2098"),
            ("What file and line are in the last stack frame?", "jobs/warehouse.py, line 117."),
        ], drawings=[line(5.0, "#fb9a62", (299, 616), (428, 615), (551, 617), (718, 616))],
    ),
    "four-edits": fixture(
        60, [page(0, "Outbound rules", "buttons"), page(15, "Shipment queue"),
             page(42, "Export settings", "settings")],
        [cue(2, "First, that button needs to say Run test. People think it actually sends something."),
         cue(17, "Second, move this column just before the delivery status. It's how we find the right row."),
         cue(31, "And take this action out. Nobody on this page should be able to bulk archive."),
         cue(46, "Last one. Start with this switch off for new workspaces. Leave existing settings as they are."),
         cue(55, "That's everything for this pass.")],
        [(0, 1100, 474), (1.8, 1518, 246), (14.8, 1410, 300), (16.9, 663, 441),
         (30.8, 1660, 365), (41.8, 1419, 790), (45.8, 1640, 553), (60, 1625, 640)],
        [
            ("What does the user want done?", "Rename Test delivery to Run test; move Warehouse immediately before Delivery status; remove Bulk archive; default Include tracking links to off for new workspaces only."),
            ("Which button is to be renamed and what is the new name?", "Test delivery becomes Run test."),
            ("Which column moves where?", "Warehouse moves immediately before Delivery status."),
            ("Which action is removed?", "Bulk archive."),
            ("Which setting should default to off, and for whom?", "Include tracking links, for new workspaces only."),
        ], drawings=[
            circle(2, 1550, 246, 69, 26), circle(17, 701, 438, 69, 23, "#fcba65"),
            line(31, "#fa7877", (1660, 347), (1752, 382), (1710, 365), (1660, 383), (1752, 346)),
            circle(45.9, 1664, 552, 44, 25, "#69d6af"),
        ], clicks=[(15, 119, 233), (42, 124, 352)],
    ),
    "hands-free-review": fixture(
        195, [page(0, "Shipment queue"), page(35, "Dispatch activity"),
              page(72, "Export settings", "settings"), page(107, "Shipment queue"),
              page(138, "Worker terminal", "terminal"), page(163, "Export settings", "settings")],
        [
            cue(1, "I locked recording so I can walk through the failed handoff from the warehouse without holding the keys. This is our normal shipment queue, and a batch like this can go through two different export steps."),
            cue(13, "I'm going to scroll down through a few rows. Most of these are ordinary traffic. The status column is just delivery progress. Keep that behavior exactly the way it is today."),
            cue(25, "The confusing part starts once a shipment needs another attempt. Let me pull up activity so you can see how support gets there."),
            cue(37, "On the activity page, we usually look for a retry somewhere in the last hour. It's easy to see that one happened, but you have to look at the queue to figure out whether the underlying item ever went out."),
            cue(52, "There are also manual checks that look a lot like retries. It's important those remain separate. I'm scrolling past a bunch of successful ones so I can show the settings that are involved."),
            cue(65, "The next page is where the export defaults are set for the workspace."),
            cue(74, "I thought this first switch was the one we should change, since this whole thing came up during an export. I'll mark it so you can see what I was looking at."),
            cue(88, "No, wait, that was the wrong one. Use this switch instead. Turn it off by default for brand new workspaces. Keep whatever existing workspaces have already chosen."),
            cue(101, "Let me go back to the shipment queue now."),
            cue(109, "There's a second change here. In the queue, when a row is retried later, show a small Retry scheduled badge alongside the shipment reference. Use the same space the row already has."),
            cue(123, "I don't want it to replace the delivery status. People still need to see whether the package itself arrived, even when the export is going to try one more time."),
            cue(141, "This is the terminal from the last run. I'm only showing it for context. The logs already have the retry details so please don't change the worker for this."),
            cue(154, "Okay, back to the settings for one final check."),
            cue(165, "On this page, keep the first switch as it is. It's the second one I'm talking about. New workspaces start with it off, and everyone else keeps the value they saved."),
            cue(179, "And the badge goes next to the shipment reference on a retried row in the queue. The existing status still tells us about delivery. That is the complete change."),
        ],
        [(0, 1011, 338), (13, 1296, 750), (35, 130, 265), (52, 1526, 817), (72, 119, 352),
         (75, 1664, 461), (88, 1664, 553), (105, 110, 234), (110, 388, 502),
         (125, 1365, 667), (138, 673, 435), (154, 605, 784), (166, 1664, 552), (195, 1178, 733)],
        [
            ("What does the user want done?", "Default Include tracking links to off for new workspaces only; leave Send export receipts alone; add a Retry scheduled badge beside the shipment reference on retried rows while preserving Delivery status."),
            ("Which switch was marked first and then corrected?", "Send export receipts."),
            ("Which switch is the corrected target?", "Include tracking links."),
            ("Where should the new badge appear?", "Beside the shipment reference in the Shipment queue, on retried rows."),
            ("What exact label should the badge show?", "Retry scheduled."),
        ], drawings=[circle(76, 1664, 461, 44, 25), circle(89, 1664, 552, 44, 25, "#75d7ab"),
                     circle(110, 416, 501, 112, 23, "#fcba65"), circle(169, 1664, 552, 44, 25)],
        clicks=[(35, 130, 265), (72, 119, 352), (107, 110, 234), (138, 103, 392), (163, 119, 352)],
        scroll=[(12, 0), (16, 560), (20, 560), (24, 940), (34, 940), (35, 0),
                (45, 0), (49, 370), (57, 370), (64, 810), (71, 810), (72, 0),
                (126, 0), (130, 460), (137, 460), (138, 0)],
    ),
    "vague-move": fixture(
        14, [page(0, "Export settings", "settings")],
        [cue(1.2, "Can you move this thing over here?"),
         cue(6.1, "Right underneath that one. Leave everything else in the same order.")],
        [(0, 1312, 577), (2.4, 1319, 739), (7.6, 1333, 506), (14, 1391, 530)],
        [
            ("What does the user want done?", "Move Redact recipient notes directly below Send export receipts, keeping all other rows in their current order."),
            ("Which setting is marked as the source?", "Redact recipient notes."),
            ("Which setting should it sit under?", "Send export receipts."),
            ("Which settings are visually between the source and destination before the change?", "Include tracking links and Use warehouse timezone."),
        ], drawings=[line(2.4, "#ff9880", (566, 746), (810, 747), (971, 746)),
                     line(5.4, "#718aff", (1450, 736), (1398, 690), (1392, 606), (1395, 505),
                          (1377, 529), (1395, 505), (1413, 529))],
    ),
    "scrolling-compare": fixture(
        40, [page(0, "January reconciliation", "compare")],
        [cue(1.5, "I'm looking at the month end numbers. Remember the value here."),
         cue(10, "Now I'm going to scroll down to the export side of the report."),
         cue(22, "Okay, this number here should match the one I showed you earlier."),
         cue(33, "Please fix the one down here. The earlier section has the right figure.")],
        [(0, 1278, 532), (2.3, 1539, 579), (11.8, 1771, 643),
         (20, 1517, 580), (26, 1575, 581), (40, 1494, 611)],
        [
            ("What does the user want done?", "Make Export ledger's Net settlement match the Posted ledger's Net settlement of $48,719.42; the export currently reads $48,179.42."),
            ("What exact value does the earlier section show for the marked row?", "$48,719.42."),
            ("What exact value does the later section show for the marked row?", "$48,179.42."),
            ("Which section should be changed?", "Export ledger."),
        ], drawings=[circle(2.3, 1560, 581, 69, 23), circle(21.0, 1560, 581, 69, 23, "#fcba65")],
        scroll=[(0, 0), (10, 0), (17, 1030), (40, 1030)],
    ),
}

SCENARIOS["pointer-occlusion"] = fixture(
    10, [page(0, "Outbound rules", "buttons", footer_code="F0-8B1rn-ZX9")],
    [cue(4.2, "What's the exact build code right here?")],
    [(0, 1440, 835), (2.9, 1480, 930), (4.0, 1541, 986),
     (7.7, 1541, 986), (10, 1520, 940)],
    [
        ("What does the user want done?", "Read the exact build code F0-8B1rn-ZX9."),
        ("What is the exact build code under the pointer?", "F0-8B1rn-ZX9."),
        ("Where is the build code displayed?", "In the lower-right footer below the rule settings."),
        ("Which page is open?", "Outbound rules."),
    ],
)

# A stress repeat of the matched-value task with a 730 ms scroll.
SCENARIOS["scrolling-fast"] = {
    **SCENARIOS["scrolling-compare"],
    "scroll": [(0, 0), (12.10, 0), (12.83, 1030), (40, 1030)],
}
