# Win prediction: first test (24 December 2026)

Can older results alone predict the 2026 Assembly election? Run `python3 model.py` (needs numpy).

- a2016/a2021/a2026.csv: number, constituency, winner, votes, %, second, votes, % (L = LDF, U = UDF, N = NDA, O = other). From Wikipedia's result tables.
- ls.csv: Lok Sabha votes by Assembly area: UDF, LDF, NDA for 2019, then for 2024. From Wikipedia's tables.
- check.py: seat totals of all five elections agree with the known results.
- test_2026.csv: the prediction for each seat beside the real winner.

The third front's share is estimated, because the tables give only the first two.
Before real use, replace these files with the Election Commission's Form 20.
