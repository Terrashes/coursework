import 'package:flutter/material.dart';

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.retry, this.message});
  final VoidCallback retry;
  final String? message;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_outlined, size: 42),
        const Text('Не удалось загрузить курсы'),
        if (message != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              message!,
              textAlign: TextAlign.center,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        FilledButton(onPressed: retry, child: const Text('Повторить')),
      ],
    ),
  );
}
