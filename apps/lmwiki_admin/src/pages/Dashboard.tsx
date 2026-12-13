import { useEffect, useState } from 'react';
import { Alert, Card, Col, Row, Statistic, Table, Typography } from 'antd';
import { api, type Stats } from '../api';

export default function Dashboard() {
  const [stats, setStats] = useState<Stats | null>(null);
  const [error, setError] = useState('');

  useEffect(() => {
    api
      .stats()
      .then(setStats)
      .catch((reason: Error) => setError(reason.message));
  }, []);

  if (error) {
    return (
      <Alert
        type="error"
        showIcon
        message="无法读取统计"
        description={`${error}。请确认服务端已启动、令牌有效，并已收到客户端事件。`}
      />
    );
  }

  return (
    <>
      <Row gutter={[16, 16]}>
        {[
          ['今日活跃设备', stats?.dau],
          ['最近 7 日', stats?.wau],
          ['最近 30 日', stats?.mau],
          ['累计参与统计安装', stats?.total_installations],
          ['新增安装（30 日）', stats?.new_installs],
        ].map(([label, value]) => (
          <Col xs={24} sm={12} lg={8} xl={4} key={String(label)}>
            <Card>
              <Statistic title={String(label)} value={Number(value ?? 0)} />
            </Card>
          </Col>
        ))}
      </Row>
      <Typography.Paragraph type="secondary" style={{ marginTop: 16 }}>
        设备活跃量不等于真实用户人数；只统计用户同意后上报的匿名安装实例。
      </Typography.Paragraph>
      <Row gutter={[16, 16]}>
        <Col xs={24} lg={12}>
          <Card title="应用版本分布" size="small">
            <Table
              size="small"
              rowKey="version"
              pagination={false}
              dataSource={stats?.versions ?? []}
              columns={[
                { title: '版本', dataIndex: 'version' },
                { title: '安装数', dataIndex: 'count' },
              ]}
            />
          </Card>
        </Col>
        <Col xs={24} lg={12}>
          <Card title="自有服务每日请求" size="small">
            <Table
              size="small"
              rowKey="day"
              pagination={false}
              dataSource={[...(stats?.requests ?? [])].reverse()}
              columns={[
                { title: '日期', dataIndex: 'day' },
                { title: '请求数', dataIndex: 'count' },
              ]}
            />
          </Card>
        </Col>
      </Row>
    </>
  );
}
