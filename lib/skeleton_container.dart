// Widget السكيليتون
import 'package:flutter/material.dart';

class SkeletonContainer extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const SkeletonContainer({
    super.key,
    required this.width,
    required this.height,
    required this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[300],
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: ShimmerLoader(),
      ),
    );
  }
}

// تأثير الشيمر (الوميض)
class ShimmerLoader extends StatefulWidget {
  const ShimmerLoader({super.key});

  @override
  State<ShimmerLoader> createState() => _ShimmerLoaderState();
}

class _ShimmerLoaderState extends State<ShimmerLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose(); // 🔹 هذا السطر الناقص
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Colors.grey[300]!, Colors.grey[100]!, Colors.grey[300]!],
              stops: [
                _controller.value - 0.3,
                _controller.value,
                _controller.value + 0.3,
              ],
            ),
          ),
        );
      },
    );
  }
}

class BuildSkeletonLoading extends StatelessWidget {
  const BuildSkeletonLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 60),

          // إعلانات السكيليتون
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemCount: 3,
              itemBuilder: (context, index) {
                return Container(
                  margin: EdgeInsets.only(
                    left: index == 0 ? 10 : 0,
                    right: index == 2 ? 20 : 0,
                  ),
                  child: SkeletonContainer(
                    width: MediaQuery.of(context).size.width * 0.9,
                    height: 150,
                    borderRadius: 25,
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),

          // عنوان اليوميات السكيليتون
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SkeletonContainer(width: 100, height: 24, borderRadius: 8),
          ),
          const SizedBox(height: 10),

          // يوميات السكيليتون
          SizedBox(
            height: 200,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              itemBuilder: (context, index) {
                return Container(
                  margin: index != 0
                      ? const EdgeInsets.symmetric(horizontal: 0)
                      : const EdgeInsets.only(left: 0, right: 15),
                  width: 130,
                  padding: const EdgeInsets.all(5),
                  child: Column(
                    children: [
                      SkeletonContainer(
                        width: 130,
                        height: 160,
                        borderRadius: 25,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),

          // عنوان الخدمات السكيليتون
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SkeletonContainer(width: 80, height: 24, borderRadius: 8),
          ),
          const SizedBox(height: 10),

          // خدمات السكيليتون
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      SkeletonContainer(
                        height: 90,
                        borderRadius: 25,
                        width: MediaQuery.of(context).size.width / 2,
                      ),
                      const SizedBox(height: 10),
                      SkeletonContainer(
                        height: 90,
                        borderRadius: 25,
                        width: MediaQuery.of(context).size.width / 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: SkeletonContainer(
                    height: 200,
                    borderRadius: 25,
                    width: MediaQuery.of(context).size.width / 4 - 20,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // عنوان المقالات السكيليتون
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SkeletonContainer(width: 80, height: 24, borderRadius: 8),
          ),
          const SizedBox(height: 10),

          // مقالات السكيليتون
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            separatorBuilder: (context, index) => const SizedBox(height: 40),
            itemCount: 3,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SkeletonContainer(
                          width: 50,
                          height: 50,
                          borderRadius: 25,
                        ),
                        const SizedBox(width: 13),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonContainer(
                              width: 120,
                              height: 16,
                              borderRadius: 8,
                            ),
                            const SizedBox(height: 4),
                            SkeletonContainer(
                              width: 80,
                              height: 12,
                              borderRadius: 6,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SkeletonContainer(
                      width: double.infinity,
                      height: 200,
                      borderRadius: 0,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            SkeletonContainer(
                              width: 40,
                              height: 40,
                              borderRadius: 20,
                            ),
                            const SizedBox(width: 8),
                            SkeletonContainer(
                              width: 40,
                              height: 40,
                              borderRadius: 20,
                            ),
                            const SizedBox(width: 8),
                            SkeletonContainer(
                              width: 40,
                              height: 40,
                              borderRadius: 20,
                            ),
                          ],
                        ),
                        SkeletonContainer(
                          width: 60,
                          height: 20,
                          borderRadius: 10,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SkeletonContainer(
                      width: double.infinity,
                      height: 16,
                      borderRadius: 8,
                    ),
                    const SizedBox(height: 8),
                    SkeletonContainer(
                      width: double.infinity,
                      height: 14,
                      borderRadius: 7,
                    ),
                    const SizedBox(height: 4),
                    SkeletonContainer(width: 100, height: 14, borderRadius: 7),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 60),
        ],
      ),
    );
  }
}
