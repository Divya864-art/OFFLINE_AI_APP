import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';

void main() {
  runApp(const OfflineAIApp());
}

class OfflineAIApp extends StatelessWidget {
  const OfflineAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Offline AI Assistant',
      theme: ThemeData.dark(),
      home: const ChatPage(),
    );
  }
}

/// ---------------- MESSAGE MODEL ----------------
class ChatMessage {
  final String text;
  final bool isUser;
  final bool isTyping;

  ChatMessage({
    required this.text,
    required this.isUser,
    this.isTyping = false,
  });
}

/// ---------------- CHAT PAGE ----------------
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController controller = TextEditingController();
  final ScrollController scrollController = ScrollController();

  bool isLoading = false;
  final List<ChatMessage> messages = [];
  final List<Map<String, String>> history = [];

  Process? backendProcess;

  // ---------------- AUTO START BACKEND ----------------
  @override
  void initState() {
    super.initState();
    startBackend();
  }

  void startBackend() async {
    backendProcess = await Process.start(
      "cmd",
      [
        "/c",
        "cd /d D:\\offline_AI_project\\backend && "
            "uvicorn server:app --host 127.0.0.1 --port 9000"
      ],
      runInShell: true, // CMD opens automatically
    );

    // small delay to allow server to start
    await Future.delayed(const Duration(seconds: 2));
  }

  @override
  void dispose() {
    backendProcess?.kill();
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  /// ---------------- ASK AI ----------------
  Future<void> askAI() async {
    if (isLoading || controller.text.trim().isEmpty) return;

    final question = controller.text.trim();

    setState(() {
      isLoading = true;
      messages.add(ChatMessage(text: question, isUser: true));
      messages.add(ChatMessage(
        text: "AI is typing…",
        isUser: false,
        isTyping: true,
      ));
      controller.clear();
    });

    _scrollToBottom();

    try {
      final res = await http.post(
        Uri.parse("http://127.0.0.1:9000/ask"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"question": question}),
      );

      final cleaned = jsonDecode(res.body)["answer"].toString().trim();

      setState(() {
        messages.removeWhere((m) => m.isTyping);

        if (cleaned.isNotEmpty) {
          messages.add(ChatMessage(text: cleaned, isUser: false));
          history.insert(0, {
            "question": question,
            "answer": cleaned,
          });
        } else {
          messages.add(ChatMessage(
            text: "⚠️ Empty response from AI",
            isUser: false,
          ));
        }
      });
    } catch (e) {
      setState(() {
        messages.removeWhere((m) => m.isTyping);
        messages.add(ChatMessage(
          text: "⚠️ Backend not reachable",
          isUser: false,
        ));
      });
    } finally {
      setState(() {
        isLoading = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 120), () {
      if (scrollController.hasClients) {
        scrollController.jumpTo(
          scrollController.position.maxScrollExtent,
        );
      }
    });
  }

  /// ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: buildLegendPanel(),
      appBar: AppBar(
        title: const Text("Offline AI Assistant"),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final msg = messages[index];
                return Align(
                  alignment:
                      msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(
                      maxWidth:
                          MediaQuery.of(context).size.width * 0.7,
                    ),
                    decoration: BoxDecoration(
                      color: msg.isUser
                          ? Colors.green[600]
                          : msg.isTyping
                              ? Colors.grey[700]
                              : Colors.grey[800],
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(msg.text),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      hintText: "Type a message…",
                      filled: true,
                    ),
                    onSubmitted: (_) => askAI(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: isLoading ? null : askAI,
                  child: isLoading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child:
                              CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text("Send"),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// ---------------- LEGEND PANEL ----------------
  Drawer buildLegendPanel() {
    return Drawer(
      child: Column(
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Colors.black87),
            child: Center(
              child: Text("Conversation History"),
            ),
          ),
          Expanded(
            child: history.isEmpty
                ? const Center(child: Text("No conversations yet"))
                : ListView.builder(
                    itemCount: history.length,
                    itemBuilder: (context, index) {
                      return ListTile(
                        title: Text(
                          history[index]["question"]!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          setState(() {
                            messages.add(ChatMessage(
                              text: history[index]["answer"]!,
                              isUser: false,
                            ));
                          });
                          _scrollToBottom();
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
