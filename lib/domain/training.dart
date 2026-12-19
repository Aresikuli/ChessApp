import 'dart:math';

enum Skill { tactics, openings, middlegame, endgames, calculation }

extension Label on Skill {
  String get label => name[0].toUpperCase() + name.substring(1);
}

/// A rating period is one first attempt. Items are fixed opponents.
class Rating {
  const Rating([this.value = 1200, this.rd = 250, this.sigma = .06]);
  final double value, rd, sigma;
  static const scale = 173.7178;

  double expected(double opponent, [double deviation = 60]) {
    final g = 1 / sqrt(1 + 3 * pow(deviation / scale, 2) / (pi * pi));
    return 1 / (1 + exp(-g * (value - opponent) / scale));
  }

  Rating update(List<({double rating, double rd, double score})> results) {
    final phi = rd / scale;
    final p2 = phi * phi;
    double information = 0, gradient = 0;
    for (final r in results) {
      final g = 1 / sqrt(1 + 3 * pow(r.rd / scale, 2) / (pi * pi));
      final e = expected(r.rating, r.rd).clamp(1e-8, 1 - 1e-8);
      information += g * g * e * (1 - e);
      gradient += g * (r.score - e);
    }
    if (results.isEmpty) {
      return Rating(value, min(350, scale * sqrt(p2 + sigma * sigma)), sigma);
    }
    final v = 1 / information, delta2 = pow(v * gradient, 2).toDouble();
    const tau = .5;
    final a = log(sigma * sigma);
    double f(double x) {
      final y = exp(x);
      return y * (delta2 - p2 - v - y) / (2 * pow(p2 + v + y, 2)) -
          (x - a) / (tau * tau);
    }

    double lo = a, hi = a - tau;
    if (delta2 > p2 + v) {
      hi = log(delta2 - p2 - v);
    } else {
      while (f(hi) < 0) {
        hi -= tau;
      }
    }
    // Bracketed bisection of the Glicko-2 volatility equation.
    for (var i = 0; i < 80 && (hi - lo).abs() > 1e-7; i++) {
      final mid = (lo + hi) / 2;
      if (f(mid) * f(lo) > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final volatility = exp((lo + hi) / 4);
    final variance = 1 / (1 / (p2 + volatility * volatility) + information);
    return Rating(
      value + scale * variance * gradient,
      min(350, scale * sqrt(variance)),
      volatility,
    );
  }
}

class Review {
  const Review(this.due, {this.reps = 0, this.days = 0, this.ease = 2.5});
  final DateTime due;
  final int reps, days;
  final double ease;
  bool get mastered => reps >= 4;

  Review grade(int quality, DateTime now) {
    RangeError.checkValueInInterval(quality, 0, 5);
    final miss = 5 - quality;
    final nextEase = max(1.3, ease + .1 - miss * (.08 + miss * .02));
    if (quality < 3) {
      return Review(now.add(const Duration(minutes: 10)), ease: nextEase);
    }
    final interval = switch (reps) {
      0 => 1,
      1 => 6,
      _ => (days * ease).round(),
    };
    return Review(
      now.add(Duration(days: interval)),
      reps: reps + 1,
      days: interval,
      ease: nextEase,
    );
  }
}

class Drill {
  const Drill(
    this.id,
    this.skill,
    this.theme,
    this.level,
    this.fen,
    this.line,
    this.prompt,
    this.note,
  );
  final String id, theme, fen, prompt, note;
  final Skill skill;
  final int level;
  final List<String> line;
  factory Drill.fromJson(Map<String, dynamic> x) => Drill(
    x['id'],
    Skill.values.byName(x['skill']),
    x['theme'],
    x['level'],
    x['fen'],
    (x['line'] as String).split(' '),
    x['prompt'],
    x['note'],
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'skill': skill.name,
    'theme': theme,
    'level': level,
    'fen': fen,
    'line': line.join(' '),
    'prompt': prompt,
    'note': note,
  };
}

typedef Attempt = ({String id, Skill skill, String theme, bool correct});

class Progress {
  final Map<Skill, Rating> ratings;
  final Map<String, Review> reviews;
  final List<Attempt> recent; // newest first
  Progress(this.ratings, this.reviews, this.recent);
  Rating rating(Skill skill) => ratings[skill] ?? const Rating();
  List<Drill> due(List<Drill> pool, DateTime now) {
    final list = pool.where((d) {
      final review = reviews[d.id];
      return review != null && !review.mastered && !review.due.isAfter(now);
    }).toList();
    list.sort((a, b) => reviews[a.id]!.due.compareTo(reviews[b.id]!.due));
    return list;
  }

  Drill? recommend(List<Drill> pool, DateTime now) {
    final queue = due(pool, now);
    if (queue.isNotEmpty) return queue.first;
    // Keep scheduled items out until due. Prefer broad coverage over repetition.
    final fresh = pool.where((d) => reviews[d.id] == null).toList();
    final lastSeen = {
      for (int i = recent.length - 1; i >= 0; i--) recent[i].id: i,
    };
    double cost(Drill d) {
      final r = rating(d.skill);
      final repeat = lastSeen[d.id] ?? -1;
      return r.value -
          .45 * r.rd +
          520 * (r.expected(d.level.toDouble()) - .75).abs() +
          (repeat < 0 ? 0 : 900 / (repeat + 1));
    }

    Drill? best;
    double minimum = double.infinity;
    for (final d in fresh) {
      final score = cost(d);
      if (score < minimum) {
        best = d;
        minimum = score;
      }
    }
    return best;
  }
}
