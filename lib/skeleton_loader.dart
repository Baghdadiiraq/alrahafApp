import 'package:flutter/material.dart';

class Skeleton extends StatefulWidget {
  final double height;
  final double width;
  final BorderRadius? radius;
  const Skeleton({
    super.key,
    this.height = 16,
    this.width = double.infinity,
    this.radius,
  });

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  late final Animation<double> _a = Tween<double>(
    begin: -1,
    end: 2,
  ).animate(_c);

  @override
  void dispose() {
    _c.dispose(); // ✅ يوقف التيكر قبل إزالة الودجت
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: widget.radius ?? BorderRadius.circular(10),
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, __) {
          return Container(
            height: widget.height,
            width: widget.width,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: const Alignment(-1, 0),
                end: const Alignment(1, 0),
                stops: const [0.2, 0.5, 0.8],
                colors: [
                  Colors.grey.shade300,
                  Colors.grey.shade200,
                  Colors.grey.shade300,
                ],
                transform: GradientRotation(_a.value),
              ),
            ),
          );
        },
      ),
    );
  }
}

class ListSkeleton extends StatelessWidget {
  final int count;
  const ListSkeleton({super.key, this.count = 6});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (_, __) => Row(
        children: [
          const Skeleton(height: 50, width: 50),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Skeleton(height: 14, width: 160),
                SizedBox(height: 8),
                Skeleton(height: 12, width: 120),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Skeleton(height: 12, width: 60),
        ],
      ),
    );
  }
}
