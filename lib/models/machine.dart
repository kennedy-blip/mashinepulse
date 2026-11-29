class Machine {
  const Machine({required this.id, required this.name, required this.type, required this.location, required this.rpm, required this.baselineRms, required this.status, this.notes = ''});
  final String id, name, type, location, status, notes;
  final int rpm;
  final double baselineRms;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'type': type, 'location': location, 'rpm': rpm, 'baselineRms': baselineRms, 'status': status, 'notes': notes};
  factory Machine.fromJson(Map<String, dynamic> json) => Machine(
    id: json['id'] as String, name: json['name'] as String, type: json['type'] as String,
    location: json['location'] as String? ?? 'Unassigned', rpm: (json['rpm'] as num?)?.toInt() ?? 1450,
    baselineRms: (json['baselineRms'] as num?)?.toDouble() ?? .12,
    status: json['status'] as String? ?? 'Healthy', notes: json['notes'] as String? ?? '',
  );
}

const starterMachines = <Machine>[
  Machine(id: 'M-001', name: 'Posho Mill Motor', type: 'Electric motor', location: 'Mill House', rpm: 1450, baselineRms: .12, status: 'Healthy', notes: 'Drive-end bearing / belt drive'),
  Machine(id: 'P-002', name: 'Borehole Pump', type: 'Submersible pump', location: 'Water Point A', rpm: 2900, baselineRms: .16, status: 'Early Wear', notes: 'Check flow and inlet conditions'),
  Machine(id: 'C-003', name: 'Milk Chiller', type: 'Compressor', location: 'Dairy Room', rpm: 1450, baselineRms: .10, status: 'Healthy', notes: 'Compressor and fan assembly'),
  Machine(id: 'G-004', name: 'Diesel Generator', type: 'Generator', location: 'Plant Shed', rpm: 1500, baselineRms: .14, status: 'Healthy', notes: 'Coupling and mounting feet'),
];
