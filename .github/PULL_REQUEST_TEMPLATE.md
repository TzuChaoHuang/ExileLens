## Summary / 摘要

<!-- Describe the change and why it is needed. 請說明這次變更與原因。 -->

## Target branch / 目標分支

- [ ] This pull request targets `develop`. / 這個 pull request 以 `develop` 為目標。

## Checks / 檢查

- [ ] `./Scripts/build-overlay.sh`
- [ ] `./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-parser`
- [ ] `./dist/ExileLens.app/Contents/MacOS/ExileLens --verify-price`

Parser report / 解析報告：`~/Library/Application Support/POE2NativeOverlay/phase3-parser.json`

Price report / 查價報告：`~/Library/Application Support/POE2NativeOverlay/price-check.json`

If the copy-then-price flow changed, also run `--verify-copy-price`. / 若複製後查價流程有變，也請執行 `--verify-copy-price`。

## Notes / 備註

<!-- Anything reviewers should know. Do not include secrets. 請勿附上秘密資料。 -->
