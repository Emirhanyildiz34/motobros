import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import '../../social/data/social_repository.dart';

const _postCategories = [
  ('Motorum', Icons.two_wheeler_rounded),
  ('Yolculuk', Icons.route_rounded),
  ('Manzara', Icons.landscape_rounded),
  ('Yol Videosu', Icons.videocam_rounded),
  ('Motorla Ben', Icons.sports_motorsports_rounded),
  ('Buluşma', Icons.groups_rounded),
];

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _stories = [];
  Object? _error;
  bool _loading = true;
  StreamSubscription<void>? _feedSub;

  Future<void> _load() async {
    try {
      final repository = ref.read(socialRepositoryProvider);
      final results = await Future.wait([
        repository.loadFeed(),
        repository.loadStories(),
      ]);
      if (!mounted) return;
      setState(() {
        _posts = results[0];
        _stories = results[1];
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _composePost() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => const _ComposeSheet(isStory: false),
    );
    if (result == true) await _load();
  }

  Future<void> _composeStory() async {
    HapticFeedback.selectionClick();
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => const _StoryCreatorPage(),
      ),
    );
    if (result == true) await _load();
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final liked = post['liked_by_me'] as bool;
    try {
      await ref
          .read(socialRepositoryProvider)
          .toggleLike(post['id'] as String, currentlyLiked: liked);
      if (!mounted) return;
      setState(() {
        post['liked_by_me'] = !liked;
        post['like_count'] = (post['like_count'] as int) + (liked ? -1 : 1);
      });
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _showComments(String postId) async {
    final repository = ref.read(socialRepositoryProvider);
    final comments = await repository.loadComments(postId);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.asphalt,
      builder: (context) => _CommentsSheet(
        postId: postId,
        initialComments: comments,
        repository: repository,
      ),
    );
    await _load();
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('İşlem tamamlanamadı: $error')));
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
    _feedSub = ref
        .read(socialRepositoryProvider)
        .watchFeedChanges()
        .listen((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _feedSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 54, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Akış',
                          style: Theme.of(
                            context,
                          ).textTheme.displayMedium?.copyWith(fontSize: 40),
                        ),
                        const SizedBox(height: 4),
                        const Text('Yoldan gelenler, sürücülerden.'),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Mesajlar ve Bildirimler',
                    onPressed: () => context.push('/sohbetler'),
                    icon: const Icon(Icons.forum_outlined),
                  ),
                  IconButton(
                    tooltip: 'Sürücü bul',
                    onPressed: () => context.push('/suruculer'),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                  ),
                  IconButton(
                    tooltip: 'Gönderi oluştur',
                    onPressed: _composePost,
                    icon: const Icon(Icons.add_box_outlined),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 104,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _StoryBubble(
                    label: 'Hikâyen',
                    isOwn: true,
                    onTap: _composeStory,
                  ),
                  ..._stories.asMap().entries.map(
                    (entry) => _StoryBubble(
                      label:
                          (entry.value['author'] as Map)['display_name']
                              as String? ??
                          (entry.value['author'] as Map)['username']
                              as String? ??
                          'Sürücü',
                      imageUrl: entry.value['image_url'] as String?,
                      onTap: () => _viewStory(entry.key),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _MessageState(
                message: 'Akış yüklenemedi.',
                detail: '$_error',
                onRetry: _load,
              ),
            )
          else if (_posts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _MessageState(
                message: 'Akış henüz sessiz.',
                detail: 'İlk sürüş anını paylaş; arkadaşların burada görsün.',
                onRetry: _composePost,
                actionLabel: 'Gönderi paylaş',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 124),
              sliver: SliverList.separated(
                itemCount: _posts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final post = _posts[index];
                  final author = post['author'] as Map;
                  return _PostCard(
                    post: post,
                    author:
                        author['display_name'] as String? ??
                        author['username'] as String? ??
                        'Sürücü',
                    onLike: () => _toggleLike(post),
                    onComment: () => _showComments(post['id'] as String),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _viewStory(int initialIndex) async {
    HapticFeedback.selectionClick();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => _StoryViewerPage(
          stories: _stories,
          initialIndex: initialIndex,
        ),
      ),
    );
  }
}

class _StoryBubble extends StatelessWidget {
  const _StoryBubble({
    required this.label,
    required this.onTap,
    this.imageUrl,
    this.isOwn = false,
  });

  final String label;
  final String? imageUrl;
  final bool isOwn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isOwn ? AppColors.rail : AppColors.ember,
                      width: 2,
                    ),
                  ),
                  child: CircleAvatar(
                    backgroundColor: AppColors.steel,
                    backgroundImage: imageUrl == null
                        ? null
                        : NetworkImage(imageUrl!),
                    child: imageUrl == null
                        ? Icon(
                            isOwn ? Icons.person : Icons.person,
                            color: AppColors.mist,
                          )
                        : null,
                  ),
                ),
                if (isOwn)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: AppColors.ember,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.ink, width: 2),
                      ),
                      child: const Icon(
                        Icons.add,
                        size: 14,
                        color: AppColors.bone,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    required this.author,
    required this.onLike,
    required this.onComment,
  });

  final Map<String, dynamic> post;
  final String author;
  final VoidCallback onLike;
  final VoidCallback onComment;

  @override
  Widget build(BuildContext context) {
    final imageUrl = post['image_url'] as String?;
    final videoUrl = post['video_url'] as String?;
    final body = post['body'] as String?;
    final category = post['post_category'] as String?;
    final authorMap = post['author'] as Map? ?? const {};
    final isPrivate = authorMap['is_private'] == true;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.asphalt,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.emberDim,
                  child: Icon(
                    Icons.two_wheeler,
                    color: AppColors.ember,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              author,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            isPrivate
                                ? Icons.lock_outline_rounded
                                : Icons.public_rounded,
                            size: 13,
                            color: isPrivate ? AppColors.fog : AppColors.live,
                          ),
                        ],
                      ),
                      if (category != null && category.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            category,
                            style: const TextStyle(
                              color: AppColors.ember,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  _timeAgo(post['published_at'] as String),
                  style: const TextStyle(color: AppColors.fog, fontSize: 12),
                ),
              ],
            ),
          ),
          if (videoUrl != null)
            _FeedVideoPlayer(url: videoUrl)
          else if (imageUrl != null)
            Image.network(
              imageUrl,
              width: double.infinity,
              height: 270,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const _MediaError(),
            ),
          if (body != null && body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(body, style: Theme.of(context).textTheme.bodyLarge),
            ),
          Row(
            children: [
              IconButton(
                onPressed: onLike,
                icon: Icon(
                  post['liked_by_me'] == true
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: post['liked_by_me'] == true
                      ? AppColors.ember
                      : AppColors.mist,
                ),
              ),
              Text('${post['like_count']}'),
              IconButton(
                onPressed: onComment,
                icon: const Icon(Icons.mode_comment_outlined),
              ),
              Text('${post['comment_count']}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComposeSheet extends StatefulWidget {
  const _ComposeSheet({required this.isStory});

  final bool isStory;

  @override
  State<_ComposeSheet> createState() => _ComposeSheetState();
}

class _ComposeSheetState extends State<_ComposeSheet> {
  final _text = TextEditingController();
  XFile? _image;
  XFile? _video;
  String _selectedCategory = 'Motorum';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final image = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
    );
    if (mounted && image != null) {
      setState(() {
        _image = image;
        _video = null;
      });
    }
  }

  Future<void> _pickVideo() async {
    final video = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (mounted && video != null) {
      setState(() {
        _video = video;
        _image = null;
        _selectedCategory = 'Yol Videosu';
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repository = ProviderScope.containerOf(
        context,
      ).read(socialRepositoryProvider);
      if (widget.isStory) {
        await repository.createStory(body: _text.text, image: _image);
      } else {
        await repository.createPost(
          body: _text.text,
          image: _image,
          video: _video,
          postCategory: _selectedCategory,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 22, 20, bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isStory ? 'Hikâyeni paylaş' : 'Gönderi paylaş',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (!widget.isStory) ...[
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _postCategories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final cat = _postCategories[i];
                      final selected = _selectedCategory == cat.$1;
                      return ChoiceChip(
                        avatar: Icon(
                          cat.$2,
                          size: 15,
                          color: selected ? AppColors.bone : AppColors.mist,
                        ),
                        label: Text(cat.$1),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat.$1),
                        selectedColor: AppColors.ember,
                        backgroundColor: AppColors.steel,
                        labelStyle: TextStyle(
                          color: selected ? AppColors.bone : AppColors.mist,
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.normal,
                        ),
                        side: BorderSide.none,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _text,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                decoration: InputDecoration(
                  hintText: widget.isStory
                      ? 'Bugünden bir kare…'
                      : 'Motorunla bugünkü anını, manzaranı veya yol videonu paylaş…',
                  counterText: '',
                ),
              ),
              if (_image != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Stack(
                    children: [
                      FutureBuilder<Uint8List>(
                        future: _image!.readAsBytes(),
                        builder: (context, snap) => ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: snap.hasData
                              ? Image.memory(
                                  snap.data!,
                                  height: 150,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                )
                              : const SizedBox(height: 150),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: GestureDetector(
                          onTap: () => setState(() => _image = null),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.ink.withValues(alpha: 0.75),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 16,
                              color: AppColors.bone,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_video != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.steel,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.videocam_rounded,
                          color: AppColors.ember,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Video seçildi: ${_video!.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.bone),
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _video = null),
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: AppColors.fog,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_outlined, size: 18),
                    label: const Text('Fotoğraf'),
                  ),
                  const SizedBox(width: 8),
                  if (!widget.isStory)
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _pickVideo,
                      icon: const Icon(Icons.videocam_outlined, size: 18),
                      label: const Text('Video'),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? 'Paylaşılıyor…' : 'Paylaş'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentsSheet extends StatefulWidget {
  const _CommentsSheet({
    required this.postId,
    required this.initialComments,
    required this.repository,
  });

  final String postId;
  final List<Map<String, dynamic>> initialComments;
  final SocialRepository repository;

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  late List<Map<String, dynamic>> _comments = widget.initialComments;
  final _text = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.repository.addComment(widget.postId, _text.text);
      _text.clear();
      final updated = await widget.repository.loadComments(widget.postId);
      if (mounted) setState(() => _comments = updated);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Text(
                'Yol notları',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Expanded(
                child: _comments.isEmpty
                    ? const Center(child: Text('İlk yorumu sen bırak.'))
                    : ListView.builder(
                        itemCount: _comments.length,
                        itemBuilder: (context, index) {
                          final comment = _comments[index];
                          final author = comment['author'] as Map;
                          return ListTile(
                            title: Text(
                              author['display_name'] as String? ??
                                  author['username'] as String? ??
                                  'Sürücü',
                            ),
                            subtitle: Text(comment['body'] as String),
                          );
                        },
                      ),
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      decoration: const InputDecoration(hintText: 'Yorum yaz…'),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(
                      Icons.send_rounded,
                      color: AppColors.ember,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.message,
    required this.detail,
    required this.onRetry,
    this.actionLabel = 'Yeniden dene',
  });

  final String message;
  final String detail;
  final VoidCallback onRetry;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(detail, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            TextButton(onPressed: onRetry, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

class _MediaError extends StatelessWidget {
  const _MediaError();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 180,
      child: Center(
        child: Icon(Icons.broken_image_outlined, color: AppColors.fog),
      ),
    );
  }
}

class _FeedVideoPlayer extends StatefulWidget {
  const _FeedVideoPlayer({required this.url});

  final String url;

  @override
  State<_FeedVideoPlayer> createState() => _FeedVideoPlayerState();
}

class _FeedVideoPlayerState extends State<_FeedVideoPlayer> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..setLooping(true)
      ..initialize().then((_) {
        if (mounted) setState(() => _initialized = true);
      }).catchError((_) {
        if (mounted) setState(() => _hasError = true);
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) return const _MediaError();
    if (!_initialized) {
      return const SizedBox(
        height: 240,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return GestureDetector(
      onTap: () {
        setState(() {
          if (_controller.value.isPlaying) {
            _controller.pause();
          } else {
            _controller.play();
          }
        });
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: _controller.value.aspectRatio,
            child: VideoPlayer(_controller),
          ),
          if (!_controller.value.isPlaying)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.ink.withValues(alpha: 0.65),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: AppColors.bone,
                size: 36,
              ),
            ),
        ],
      ),
    );
  }
}

String _timeAgo(String iso) {
  final date = DateTime.tryParse(iso)?.toLocal();
  if (date == null) return '';
  final difference = DateTime.now().difference(date);
  if (difference.inMinutes < 1) return 'şimdi';
  if (difference.inHours < 1) return '${difference.inMinutes} dk';
  if (difference.inDays < 1) return '${difference.inHours} sa';
  return '${difference.inDays} gün';
}

// ─────────────────────────────────────────────────────────────────────────────
// Instagram-style Story Creator
// ─────────────────────────────────────────────────────────────────────────────
class _StoryCreatorPage extends ConsumerStatefulWidget {
  const _StoryCreatorPage();

  @override
  ConsumerState<_StoryCreatorPage> createState() => _StoryCreatorPageState();
}

class _StoryCreatorPageState extends ConsumerState<_StoryCreatorPage> {
  final _text = TextEditingController();
  XFile? _image;
  Uint8List? _imageBytes;
  int _gradientIndex = 0;
  bool _saving = false;
  String? _error;

  static const _gradients = [
    [Color(0xFF1A1E28), Color(0xFF0A0A0C)],
    [Color(0xFF3A180D), Color(0xFF101218)],
    [Color(0xFF0E2923), Color(0xFF0A0A0C)],
    [Color(0xFF231838), Color(0xFF0A0A0C)],
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _image = picked;
        _imageBytes = bytes;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Fotoğraf seçilemedi: $e');
    }
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(socialRepositoryProvider)
          .createStory(body: _text.text, image: _image);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = _gradients[_gradientIndex];
    final canShare =
        !_saving && (_image != null || _text.text.trim().isNotEmpty);

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.bone),
                  ),
                  const Expanded(
                    child: Text(
                      'Hikâye Oluştur',
                      style: TextStyle(
                        color: AppColors.bone,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: canShare ? _submit : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.ember,
                      foregroundColor: AppColors.bone,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                    ),
                    child: Text(_saving ? 'Paylaşılıyor…' : 'Paylaş'),
                  ),
                ],
              ),
            ),

            // 9:16 Story canvas
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_imageBytes != null)
                        Image.memory(_imageBytes!, fit: BoxFit.cover)
                      else
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: colors,
                            ),
                          ),
                        ),

                      // Dark bottom scrim for caption readability
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.15),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.7),
                              ],
                              stops: const [0.0, 0.45, 1.0],
                            ),
                          ),
                        ),
                      ),

                      // Photo picker prompt when no image selected
                      if (_imageBytes == null)
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Kare ekle',
                                style: TextStyle(
                                  color: AppColors.bone,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _CanvasPickBtn(
                                    icon: Icons.camera_alt_rounded,
                                    label: 'Kamera',
                                    onTap: () => _pickImage(ImageSource.camera),
                                  ),
                                  const SizedBox(width: 12),
                                  _CanvasPickBtn(
                                    icon: Icons.photo_library_rounded,
                                    label: 'Galeri',
                                    onTap: () =>
                                        _pickImage(ImageSource.gallery),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                      // Remove photo chip
                      if (_imageBytes != null)
                        Positioned(
                          top: 12,
                          right: 12,
                          child: GestureDetector(
                            onTap: _saving
                                ? null
                                : () => setState(() {
                                    _image = null;
                                    _imageBytes = null;
                                  }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.ink.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                    color: AppColors.bone,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Fotoğrafı kaldır',
                                    style: TextStyle(
                                      color: AppColors.bone,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // Caption input at bottom of canvas
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: TextField(
                          controller: _text,
                          maxLines: 3,
                          minLines: 1,
                          maxLength: 280,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            color: AppColors.bone,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Hikâyene bir yazı ekle…',
                            hintStyle: const TextStyle(color: AppColors.mist),
                            counterText: '',
                            filled: true,
                            fillColor: AppColors.ink.withValues(alpha: 0.55),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),

            // Bottom toolbar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed:
                        _saving ? null : () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Galeri'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed:
                        _saving ? null : () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('Kamera'),
                  ),
                  const Spacer(),
                  if (_imageBytes == null)
                    Row(
                      children: List.generate(_gradients.length, (i) {
                        final selected = i == _gradientIndex;
                        return GestureDetector(
                          onTap: () => setState(() => _gradientIndex = i),
                          child: Container(
                            width: 24,
                            height: 24,
                            margin: const EdgeInsets.only(left: 6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: _gradients[i]),
                              border: Border.all(
                                color: selected
                                    ? AppColors.ember
                                    : AppColors.rail,
                                width: selected ? 2.5 : 1,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CanvasPickBtn extends StatelessWidget {
  const _CanvasPickBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.steel.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.ember, size: 28),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.bone,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Instagram-style Story Viewer
// ─────────────────────────────────────────────────────────────────────────────
class _StoryViewerPage extends StatefulWidget {
  const _StoryViewerPage({
    required this.stories,
    required this.initialIndex,
  });

  final List<Map<String, dynamic>> stories;
  final int initialIndex;

  @override
  State<_StoryViewerPage> createState() => _StoryViewerPageState();
}

class _StoryViewerPageState extends State<_StoryViewerPage> {
  late int _index = widget.initialIndex;

  void _prev() {
    if (_index > 0) setState(() => _index--);
  }

  void _next() {
    if (_index < widget.stories.length - 1) {
      setState(() => _index++);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final story = widget.stories[_index];
    final author = story['author'] as Map? ?? const {};
    final imageUrl = story['image_url'] as String?;
    final body = story['body'] as String?;
    final createdAt = story['created_at'] as String?;

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: GestureDetector(
        onTapUp: (details) {
          final width = MediaQuery.sizeOf(context).width;
          if (details.globalPosition.dx < width * 0.33) {
            _prev();
          } else {
            _next();
          }
        },
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (imageUrl != null)
                Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const _MediaError(),
                )
              else
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF3A180D), Color(0xFF0A0A0C)],
                    ),
                  ),
                ),

              // Top progress bars + author header
              Positioned(
                top: 8,
                left: 12,
                right: 12,
                child: Column(
                  children: [
                    Row(
                      children: List.generate(widget.stories.length, (i) {
                        return Expanded(
                          child: Container(
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: i <= _index
                                  ? AppColors.bone
                                  : AppColors.bone.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 17,
                          backgroundColor: AppColors.steel,
                          child: Icon(
                            Icons.person,
                            size: 18,
                            color: AppColors.bone,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  author['display_name'] as String? ??
                                      author['username'] as String? ??
                                      'Sürücü',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.bone,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (createdAt != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  _timeAgo(createdAt),
                                  style: const TextStyle(
                                    color: AppColors.mist,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.bone,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Caption overlay
              if (body != null && body.isNotEmpty)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 36,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.ink.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      body,
                      textAlign: imageUrl == null
                          ? TextAlign.center
                          : TextAlign.start,
                      style: TextStyle(
                        color: AppColors.bone,
                        fontSize: imageUrl == null ? 20 : 15,
                        fontWeight: imageUrl == null
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
