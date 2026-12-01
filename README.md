# TNote

Web 编辑器支持 Blackboard V6 笔记 ZIP 和本地 Cloud Note `data.mdb`。打开后可切换页面、预览已保存的笔迹，并添加或撤销临时笔迹。临时笔迹不会写回源文件。

`board_editor/lib/v6_codec.dart` 独立于 Flutter UI，读取页面索引、V6 页头、快照和笔迹数据源。界面只预览背景色和笔迹，不渲染图片、文字等其他图元，也不读取录制时间线。Cloud Note MDB 只读预览数据库里的原始笔迹采样，不重建变换或删除状态，也不会连接云服务。Sketch 和 SimpleBoard 仍不受支持；`reports/` 和 `tools/` 保留为历史研究资料。

```sh
cd board_editor
flutter pub get
flutter test
flutter build web --release --no-web-resources-cdn
python -m http.server 8765 --bind 127.0.0.1 --directory build/web
```

访问 `http://127.0.0.1:8765`，可用[原生 V6 样例](reports/evidence/board/native-v6-recording.zip)或[双页 Cloud Note MDB](reports/evidence/board/page_mdb/native-v6-two-pages.mdb)试用。
