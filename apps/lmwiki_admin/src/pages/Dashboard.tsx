import { useEffect, useState } from 'react';
import { Alert, Card, Col, Row, Statistic, Table, Typography } from 'antd';
import { api, type Stats } from '../api';

function formatTime(value?: string | null): string {
  if (!value) return '—';
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return value;
  return parsed.toLocaleString('zh-CN', { hour12: false });
}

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

  const cards: [string, number][] = [
    ['今日活跃设备', stats?.dau ?? 0],
    ['近 7 日活跃设备', stats?.wau ?? 0],
    ['近 30 日活跃设备', stats?.mau ?? 0],
    ['累计参与统计安装', stats?.total_installations ?? 0],
    ['新增安装（30 日）', stats?.new_installs ?? 0],
    ['词条打开（30 日）', stats?.totals?.opens ?? 0],
    ['登录用户（30 日）', stats?.totals?.logins ?? 0],
  ];

  return (
    <>
      <Row gutter={[16, 16]}>
        {cards.map(([label, value]) => (
          <Col xs={24} sm={12} lg={8} xl={6} key={label}>
            <Card>
              <Statistic title={label} value={Number(value)} />
            </Card>
          </Col>
        ))}
      </Row>
      <Typography.Paragraph type="secondary" style={{ marginTop: 16 }}>
        设备活跃量不等于真实用户人数；只统计用户在隐私政策中同意后上报的安装实例。
        原始事件保留 90 天，登录用户与词条排行只覆盖该保留期内的数据。
      </Typography.Paragraph>
      <Row gutter={[16, 16]}>
        <Col xs={24} lg={12}>
          <Card title="近 30 日趋势" size="small">
            <Table
              size="small"
              rowKey="day"
              pagination={false}
              scroll={{ y: 360 }}
              dataSource={[...(stats?.daily ?? [])].reverse()}
              columns={[
                { title: '日期', dataIndex: 'day' },
                { title: '活跃设备', dataIndex: 'devices' },
                { title: '词条打开', dataIndex: 'opens' },
                { title: '登录', dataIndex: 'logins' },
              ]}
            />
          </Card>
        </Col>
        <Col xs={24} lg={12}>
          <Card title="登录用户" size="small">
            <Table
              size="small"
              rowKey="username"
              pagination={false}
              scroll={{ y: 360 }}
              dataSource={stats?.logins ?? []}
              columns={[
                { title: 'Wikidot 用户名', dataIndex: 'username' },
                { title: '活跃天数', dataIndex: 'days' },
                { title: '最近登录', dataIndex: 'last_seen', render: formatTime },
              ]}
            />
          </Card>
        </Col>
        <Col xs={24} lg={12}>
          <Card title="词条打开排行（30 日）" size="small">
            <Table
              size="small"
              rowKey="slug"
              pagination={false}
              scroll={{ y: 360 }}
              dataSource={stats?.articles ?? []}
              columns={[
                { title: '词条 slug', dataIndex: 'slug' },
                { title: '打开次数', dataIndex: 'opens' },
                { title: '设备数', dataIndex: 'devices' },
                { title: '最近打开', dataIndex: 'last_open', render: formatTime },
              ]}
            />
          </Card>
        </Col>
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
          <Card
            title="自有服务每日请求"
            size="small"
            style={{ marginTop: 16 }}
          >
            <Table
              size="small"
              rowKey="day"
              pagination={false}
              scroll={{ y: 240 }}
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
