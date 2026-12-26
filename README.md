# asteroid_ephemeris_lite

[简体中文](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/README.md) | [English](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/README.en.md)

用于 Dart 与 Flutter 的轻量小行星星历包。提供九个小天体在固定 J2000 平黄道坐标轴中的日心和地心几何位置，返回三维 AU 向量。纯 Dart 实现，支持 Dart VM 和 Dart Web。

本包移植自 [`asteroid-ephemeris-lite`](https://www.npmjs.com/package/asteroid-ephemeris-lite)，依赖 [`ephemeris_lite`](https://pub.dev/packages/ephemeris_lite) 完成坐标转换和地球位置计算。小行星系数单独发布，不增加天文历法主包的安装体积。

**1.4.0** — 九颗小天体可按名称单独导入，地心坐标使用同版地球模型。

## 安装

```yaml
dependencies:
  ephemeris_lite: ^1.4.0
  asteroid_ephemeris_lite: ^1.4.0
```

运行 `dart pub get`，Flutter 项目使用 `flutter pub get`。

## 使用

```dart
import 'package:asteroid_ephemeris_lite/asteroid_ephemeris_lite.dart';
import 'package:ephemeris_lite/ephemeris_lite.dart';

void main() {
  const jdTT = 2451545.0;
  final ceresFromSun = asteroidHeliocentricPosition(Asteroid.ceres, jdTT);
  final chironFromEarth = asteroidGeocentricPosition(
    Asteroid.chiron,
    jdTT,
    accuracy: Accuracy.accurate,
  );
  print(ceresFromSun);
  print(chironFromEarth);
}
```

完整示例见 [`example/main.dart`](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/example/main.dart)。

支持 Ceres、Pallas、Juno、Vesta、Eros、1181 Lilith，以及 Chiron、Pholus、Nessus。`Asteroid.lilith1181` 明确指编号 1181 的小行星，不是月球远地点相关的“黑月莉莉丝”。

## 时间与坐标

- 输入为有限的 `JD(TT)`，范围为天文纪年 -3000～3000 年。
- 输出为固定 J2000 平黄道与平春分点坐标轴中的 AU 向量。
- 日心接口以太阳为中心；地心接口减去所选 `accuracy` 档位的地球日心位置。
- `accuracy` 只影响地心接口采用的地球模型，不改变小行星模型。
- 结果为几何位置，不含光行时、光行差、引力偏折、岁差章动或地形视差。
- 离线源样本使用 TDB；TT 与 TDB 的毫秒级周期差远小于本轻量模型的误差预算。

## 模型与精度

六个中低偏心率对象使用分段轨道要素 Poisson 模型；三个半人马对象使用自适应分段的 Cartesian Chebyshev 模型。每个分段在边界附近使用五次平滑校正，以保持位置连续。当前接口不提供小行星速度，因此不承诺解析速度精度。

只用固定天体时，建议调用 `ceresHeliocentricPosition(jdTT)` 或 `chironGeocentricPosition(jdTT, accuracy: Accuracy.mid)`，前缀可替换为任意 `Asteroid` 枚举成员名。这样编译器可裁掉其他天体的数据。动态选择仍用原通用接口；每颗星仅在首次使用时解码。

前六颗按轨道要素分别量化，长期项使用更细步长；三颗半人马的坐标系数使用 32 km 步长。步长不代表位置误差上限。分段边界、频率不变。

下表引用 JS 版相同量化表的验证结果，是九颗合计 1,207,800 个日心样本（分段附近及较短的 JPL 区间额外采样，官方与积分延长数据来源见下文）相对离线基准向量的观测结果，不是对任意时刻的严格上界。公开的 `asteroidModelInfo.positionErrorBudgetKm` 使用更保守的回归阈值。

| 对象 | 三维位置 RMS | 三维位置最大值 | 方向最大值 |
| --- | ---: | ---: | ---: |
| Ceres | 14,772 km | 59,372 km | 32.090″ |
| Pallas | 25,481 km | 164,307 km | 129.428″ |
| Juno | 46,987 km | 252,740 km | 172.564″ |
| Vesta | 13,321 km | 40,466 km | 24.223″ |
| Eros | 20,578 km | 102,249 km | 123.671″ |
| 1181 Lilith | 7,380 km | 45,166 km | 27.886″ |
| Chiron | 613 km | 4,496 km | 0.520″ |
| Pholus | 612 km | 5,039 km | 0.592″ |
| Nessus | 537 km | 1,370 km | 0.108″ |

这些模型适合体积受限应用中的近似位置、可视化和候选事件筛选。测量归算、掩星预报、航天器导航或需要公里级保证的工作，应直接使用覆盖相应年代的 JPL SPK 或其他经过验证的数值星历。

## 数据来源与长年代限制

- Ceres、Pallas、Juno、Vesta 在完整发布范围内使用 JPL `sb441-n16` 样本。
- Eros 约 1550～2650 年使用 JPL `sb441-n373s`；范围外来自项目离线生成的连续数值积分数据。
- 1181 Lilith、Chiron、Pholus、Nessus 约 1799～2101 年使用 JPL Horizons SPK；范围外来自同一离线数据工程的连续数值积分扩展。

后两类对象在官方 SPK 区间外不应描述为 JPL 直接星历。长年代结果还受初始轨道、扰动模型及近距离遭遇的混沌放大影响，年代越远不确定性通常越大。

## 许可证与来源

[MPL-2.0](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/LICENSE) · [中文第三方声明](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/THIRD_PARTY_NOTICES.zh-CN.md) · [Third-party notices](https://github.com/RedSC1/dart-asteroid-ephemeris-lite/blob/main/THIRD_PARTY_NOTICES.md)
