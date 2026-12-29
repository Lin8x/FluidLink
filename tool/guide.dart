import 'dart:io';

import 'package:fluidlink/core/guide.dart';

void main() => File('docs/remote-access.md').writeAsStringSync(guideMarkdown());
