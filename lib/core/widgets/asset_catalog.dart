import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';

const Map<String, String> _vehicleWebpMap = {
  'pickup': 'assets/images/3d/vehicles/pickup.webp',
  'box_truck': 'assets/images/3d/vehicles/box_truck.webp',
  'light_duty': 'assets/images/3d/vehicles/light_duty_truck.webp',
  'medium_duty': 'assets/images/3d/vehicles/medium_duty_truck.webp',
  'heavy_duty': 'assets/images/3d/vehicles/heavy_duty_truck.webp',
  'container': 'assets/images/3d/vehicles/container_truck.webp',
};

const Map<String, String> _cargoWebpMap = {
  'general': 'assets/images/3d/cargo/cardboard_boxes.webp',
  'electronics': 'assets/images/3d/cargo/parcels.webp',
  'food_beverage': 'assets/images/3d/cargo/crates.webp',
  'industrial': 'assets/images/3d/cargo/pallets.webp',
  'fragile': 'assets/images/3d/cargo/parcels.webp',
  'other': 'assets/images/3d/cargo/cardboard_boxes.webp',
};

const Map<String, String> _environmentWebpMap = {
  'warehouse': 'assets/images/3d/environments/warehouse.webp',
  'loading_dock': 'assets/images/3d/environments/loading_dock.webp',
  'distribution_center': 'assets/images/3d/environments/distribution_center.webp',
  'logistics_yard': 'assets/images/3d/environments/logistics_yard.webp',
  'truck_and_warehouse': 'assets/images/3d/environments/truck_and_warehouse.webp',
};

const Map<String, String> _editorialPhotoMap = {
  'dispatch_hub': 'assets/images/photos/dispatch_hub.jpg',
  'warehouse_dock': 'assets/images/photos/warehouse_dock.jpg',
  'freight_highway': 'assets/images/photos/freight_highway.jpg',
  'qr_warehouse_scan': 'assets/images/photos/qr_warehouse_scan.jpg',
};

String vehicleCatalogAsset(String vehicleType) =>
    _vehicleWebpMap[vehicleType] ?? _vehicleWebpMap['box_truck']!;

String cargoCatalogAsset(String category) =>
    _cargoWebpMap[category] ?? _cargoWebpMap['general']!;

String environmentAsset(String name) =>
    _environmentWebpMap[name] ?? _environmentWebpMap['warehouse']!;

String editorialPhotoAsset(String name) =>
    _editorialPhotoMap[name] ?? 'assets/images/dispatch-night.jpg';

String editorialFallbackAsset(String name) => switch (name) {
  'warehouse_dock' || 'qr_warehouse_scan' => 'assets/images/logistics-yard.jpg',
  _ => 'assets/images/dispatch-night.jpg',
};

class CatalogThumbnail extends StatelessWidget {
  const CatalogThumbnail({
    super.key,
    required this.assetPath,
    required this.fallbackIcon,
    this.width = 64,
    this.height = 48,
    this.fit = BoxFit.cover,
  });

  final String assetPath;
  final IconData fallbackIcon;
  final double width;
  final double height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: FleetRadius.control,
    child: ColoredBox(
      color: FleetColors.alternate,
      child: Image.asset(
        assetPath,
        width: width,
        height: height,
        fit: fit,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => SizedBox(
          width: width,
          height: height,
          child: Icon(fallbackIcon, color: FleetColors.red, size: 22),
        ),
      ),
    ),
  );
}
