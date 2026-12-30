/// What the app asks of Android itself: the dialler, the pages of a PDF, saving and choosing
/// a backup, and the list of recent apps.
library;

import 'package:flutter/services.dart';

const _channel = MethodChannel('warranty_keeper/phone');

/// Opens the dialler with the number filled in. Nothing is rung until the person presses call.
Future<void> Function(String number) dial = (number) => _channel.invokeMethod<void>('dial', number);

/// How many pages a PDF has. Throws a [PlatformException] with code "locked" when it needs
/// a password, or the one given is wrong.
Future<int> Function(String path, String? password) pdfPageCount =
    (path, password) async => (await _channel.invokeMethod<int>('pdfPageCount', {'path': path, 'password': password}))!;

/// One page as a picture, [width] pixels wide.
Future<Uint8List> Function(String path, int page, int width, String? password) pdfPage = (path, page, width, password) async =>
    (await _channel.invokeMethod<Uint8List>('pdfPage', {'path': path, 'page': page, 'width': width, 'password': password}))!;

/// Asks where to keep a copy of the file at [path], in the phone's own folders or a cloud
/// drive. True once it is written there, false if the person backed out.
Future<bool> Function(String path, String name) saveFile =
    (path, name) async => (await _channel.invokeMethod<bool>('saveFile', {'path': path, 'name': name}))!;

/// Lets the person choose a file and gives back the path of a copy of it, or null.
Future<String?> Function() pickBackup = () => _channel.invokeMethod<String>('pickFile');

/// Leaves the app's picture out of the list of recent apps (Android 13 and later).
Future<void> Function(bool hide) hideFromRecents = (hide) => _channel.invokeMethod<void>('hideFromRecents', hide);
