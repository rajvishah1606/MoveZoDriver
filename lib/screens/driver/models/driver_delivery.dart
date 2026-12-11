class DriverDelivery {
  const DriverDelivery({
    required this.customerName,
    required this.orderId,
    required this.vehicle,
    required this.destination,
    required this.arrivalTime,
    required this.distance,
    required this.baseFare,
    required this.fuelCharge,
    required this.tollCharge,
    required this.platformFee,
    required this.gst,
    required this.smartReturnSaving,
    this.waitAndSave = 0,
    this.coupon = 0,
    required this.gstin,
  });

  final String customerName;
  final String orderId;
  final String vehicle;
  final String destination;
  final String arrivalTime;
  final String distance;
  final int baseFare;
  final int fuelCharge;
  final int tollCharge;
  final int platformFee;
  final int gst;
  final int smartReturnSaving;
  final int waitAndSave;

  /// Coupon savings; the total is after it.
  final int coupon;
  final String gstin;

  int get totalFare =>
      baseFare +
      fuelCharge +
      tollCharge +
      platformFee +
      gst -
      smartReturnSaving -
      waitAndSave -
      coupon;

  static const sample = DriverDelivery(
    customerName: 'Mahesh Y.',
    orderId: 'ORD-458921',
    vehicle: 'Pickup Truck · Up to 1500 kg',
    destination: 'Mumbai Delivery Hub',
    arrivalTime: '02:15 PM',
    distance: '10 KM',
    baseFare: 1250,
    fuelCharge: 180,
    tollCharge: 120,
    platformFee: 45,
    gst: 85,
    smartReturnSaving: 260,
    gstin: 'GSTIN7832B382B1',
  );
}
